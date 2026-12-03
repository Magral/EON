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
columns[#columns + 1] = "founder_lineages"
columns[#columns + 1] = "founder_roles"
columns[#columns + 1] = "subsistence_modes"
local function sorted_keys(set)
    local result = {}
    for key in pairs(set) do result[#result + 1] = key end
    table.sort(result)
    return table.concat(result, ",")
end
io.stdout:setvbuf("line")
print(table.concat(columns, "\t"))

local totals, reached = {}, {}
local sapient, surviving = 0, 0
local all_founder_lineages = {}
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
    local species_by_id, founder_lineages, founder_roles, subsistence_modes = {}, {}, {}, {}
    for _, species in ipairs(world.planet.biosphere.species) do species_by_id[species.id] = species end
    for _, society in ipairs(civilization.societies) do
        local founder = species_by_id[society.species_id]
        assert(founder, "missing biological origin for " .. society.id .. " in seed " .. seed)
        local lineage = founder.lineage_id or founder.id
        local root = lineage:match("^([^/]+)") or lineage
        founder_lineages[root], all_founder_lineages[root] = true, true
        founder_roles[founder.role or "unknown"] = true
        subsistence_modes[society.subsistence or "generalist"] = true
        local innovation = society.technologies[2]
        if innovation == "managed_filtration" then aquatic = aquatic + 1 end
        if innovation == "seasonal_ranges" then pastoral = pastoral + 1 end
    end
    row[#row + 1] = aquatic
    row[#row + 1] = pastoral
    row[#row + 1] = climate.orbit and "yes" or "no"
    row[#row + 1] = string.format("%.3f", minimum_light)
    row[#row + 1] = sorted_keys(founder_lineages)
    row[#row + 1] = sorted_keys(founder_roles)
    row[#row + 1] = sorted_keys(subsistence_modes)
    print(table.concat(row, "\t"))
end

io.stderr:write(string.format("%d worlds over %d years, sapience %d, survivors %d\n",
    count, years, sapient, surviving))
io.stderr:write("biological founder lineages: " .. sorted_keys(all_founder_lineages) .. "\n")
for era_index, era in ipairs(eras) do
    io.stderr:write(string.format("%s: %d\n", era.id, reached[era_index]))
end
for _, kind in ipairs(outcomes) do
    io.stderr:write(string.format("%s: %d\n", kind, totals[kind] or 0))
end
