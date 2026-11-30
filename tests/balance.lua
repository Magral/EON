-- Usage: lua5.1 tests/balance.lua [first world index] [world count] [years]
local EON = require "scripts.eon"
local first = tonumber(arg[1] or "1")
local count = tonumber(arg[2] or "16")
local years = tonumber(arg[3] or "1000")

local function is_integer(value, minimum, maximum)
    return value and value >= minimum and value <= maximum and value % 1 == 0
end

assert(is_integer(first, 1, 2147483646), "invalid first world index")
assert(is_integer(count, 1, 2147483647 - first), "invalid world count")
assert(is_integer(years, 1, 1000), "invalid years")

local function finite_nonnegative(value, label)
    assert(type(value) == "number" and value == value and value < math.huge and value >= 0,
        label .. " must be finite and non-negative")
end

local function validate_civilization(world, seed, year)
    local civilization = world.civilization
    local species_by_id = {}
    for _, species in ipairs(world.planet.biosphere.species) do species_by_id[species.id] = species end

    local society_by_id, society_settlement_pop = {}, {}
    local living_societies = 0
    for _, society in ipairs(civilization.societies) do
        assert(type(society.id) == "string" and species_by_id[society.species_id],
            string.format("seed %d year %d has society without a biological origin", seed, year))
        finite_nonnegative(society.population, "society population")
        society_by_id[society.id] = society
        society_settlement_pop[society.id] = 0
        if society.population > 0 then living_societies = living_societies + 1 end
    end

    local living_settlements, society_population = 0, 0
    for _, settlement in ipairs(civilization.settlements) do
        local society = society_by_id[settlement.civilization_id]
        assert(society and world.planet.map.regions[settlement.region_id],
            string.format("seed %d year %d has orphan settlement", seed, year))
        finite_nonnegative(settlement.population, "settlement population")
        finite_nonnegative(settlement.food or 0, "settlement food")
        finite_nonnegative(settlement.materials or 0, "settlement materials")
        finite_nonnegative(settlement.harvest or 0, "settlement harvest")
        finite_nonnegative(settlement.mined or 0, "settlement mining")
        society_settlement_pop[society.id] = society_settlement_pop[society.id] + settlement.population
        society_population = society_population + settlement.population
        if settlement.population > 0 then living_settlements = living_settlements + 1 end
    end

    for id, society in pairs(society_by_id) do
        local transferred = society_settlement_pop[id]
        assert(math.abs(transferred - society.population) <= math.max(0.00001, transferred * 0.000001),
            string.format("seed %d year %d society/settlement population mismatch", seed, year))
    end
    finite_nonnegative(civilization.population, "civilization population")
    local legacy_population = tonumber(civilization.legacy_population) or 0
    assert(math.abs(civilization.population - legacy_population - society_population)
        <= math.max(0.00001, civilization.population * 0.000001),
        string.format("seed %d year %d civilization population does not balance", seed, year))
    assert(civilization.living_societies == living_societies,
        string.format("seed %d year %d living society aggregate mismatch", seed, year))
    assert(civilization.settlement_count == living_settlements,
        string.format("seed %d year %d settlement aggregate mismatch", seed, year))

    for _, region in ipairs(world.planet.map.regions) do
        finite_nonnegative(region.minerals or 0, "regional minerals")
        assert(type(region.pollution) == "number" and region.pollution == region.pollution
            and region.pollution >= 0 and region.pollution <= 1,
            string.format("seed %d year %d regional pollution outside [0,1]", seed, year))
    end
end

local eras = EON.Technology.eras()
local outcomes = { "sustainable", "fragile", "collapse", "extinction", "unrealized", "pending" }
local columns = {
    "seed", "sapience_year", "living_at_horizon", "historical_societies", "peak_population",
    "living_species", "first_outcome", "outcome_year", "longest_without_society_after_emergence"
}
for _, era in ipairs(eras) do
    columns[#columns + 1] = era.id .. "_year"
end
columns[#columns + 1] = "aquatic_innovations"
columns[#columns + 1] = "pastoral_innovations"
columns[#columns + 1] = "orbital_cycle"
columns[#columns + 1] = "minimum_light"
io.stdout:setvbuf("line")
print(table.concat(columns, "\t"))

local totals, reached = {}, {}
local sapient, surviving = 0, 0
for index = first, first + count - 1 do
    -- Permute the positive 31-bit seed space so neighboring indices exercise distant seeds.
    local seed = index * 104729 % 2147483647
    local world = EON.WorldGen.generate(seed)
    local rng = EON.RNG.for_biosphere(world)
    local climate = world.planet.climate
    local minimum_light = climate.insolation or 1
    local first_sapience, first_era = nil, {}
    local absence, longest_absence = 0, 0
    for year = 1, years do
        EON.Biosphere.step(world, rng)
        validate_civilization(world, seed, year)
        minimum_light = math.min(minimum_light, climate.insolation or 1)
        assert(world.meta.year == year and world.planetary.last_year == year,
            string.format("seed %d stopped at year %d", seed, year))
        local civilization = world.civilization
        if civilization.living_societies > 0 then
            first_sapience = first_sapience or year
            absence = 0
        elseif first_sapience then
            absence = absence + 1
            longest_absence = math.max(longest_absence, absence)
        end
        for _, society in ipairs(civilization.societies) do
            if society.population > 0 and not society.extinct then
                local era_index = society.technology.era + 1
                first_era[era_index] = first_era[era_index] or year
            end
        end
        if world.planetary.outcome and not world.planetary.observing then
            assert(EON.Planetary.observe(world))
        end
    end
    local civilization = world.civilization
    local outcome = world.planetary.outcome
    local kind = outcome and outcome.kind or "pending"
    totals[kind] = (totals[kind] or 0) + 1
    sapient = sapient + (first_sapience and 1 or 0)
    surviving = surviving + (civilization.living_societies > 0 and 1 or 0)
    local row = { seed, first_sapience or "", civilization.living_societies, #civilization.societies,
        string.format("%.0f", world.planetary.peak_population), world.planet.biosphere.living_species,
        kind, outcome and outcome.year or "", longest_absence }
    for era_index = 1, #eras do
        row[#row + 1] = first_era[era_index] or ""
        reached[era_index] = (reached[era_index] or 0) + (first_era[era_index] and 1 or 0)
    end
    local aquatic, pastoral = 0, 0
    for _, society in ipairs(civilization.societies) do
        local innovation = society.technologies[2]
        if innovation == "managed_filtration" then aquatic = aquatic + 1 end
        if innovation == "seasonal_ranges" then pastoral = pastoral + 1 end
    end
    row[#row + 1] = aquatic
    row[#row + 1] = pastoral
    row[#row + 1] = climate.orbit and "yes" or "no"
    row[#row + 1] = string.format("%.3f", minimum_light)
    print(table.concat(row, "\t"))
end

if years >= 1000 and count >= 16 then
    local minimum_coverage = { 0.50, 0.25, 0.25, 0.1875, 0.1875 }
    assert(sapient >= math.ceil(count * 0.50),
        string.format("sapience reached in %d/%d worlds; minimum is %d", sapient, count,
            math.ceil(count * 0.50)))
    for era_index, share in ipairs(minimum_coverage) do
        local seen = reached[era_index] or 0
        local minimum = math.ceil(count * share)
        assert(seen >= minimum,
            string.format("%s reached in %d/%d worlds; minimum is %d",
                eras[era_index].id, seen, count, minimum))
    end
end

io.stderr:write(string.format("%d worlds over %d years, sapience %d, survivors %d\n",
    count, years, sapient, surviving))
for era_index, era in ipairs(eras) do
    io.stderr:write(string.format("%s: %d\n", era.id, reached[era_index]))
end
for _, kind in ipairs(outcomes) do
    io.stderr:write(string.format("%s: %d\n", kind, totals[kind] or 0))
end
