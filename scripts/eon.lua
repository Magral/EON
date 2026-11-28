local EON = {}

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function clone(value)
    if type(value) ~= "table" then return value end
    local result = {}
    for key, item in pairs(value) do result[key] = clone(item) end
    return result
end

-- Deterministic Park-Miller generator; arithmetic stays within Lua number precision.
local RNG = {}
RNG.__index = RNG
local MODULUS = 2147483647
local MULTIPLIER = 48271

function RNG.new(seed)
    local value = math.floor(math.abs(tonumber(seed) or 1)) % (MODULUS - 1) + 1
    return setmetatable({ state = value }, RNG)
end

function RNG:next_int()
    self.state = (self.state * MULTIPLIER) % MODULUS
    return self.state
end

function RNG:float()
    return (self:next_int() - 1) / (MODULUS - 1)
end

function RNG:int(minimum, maximum)
    minimum, maximum = math.floor(minimum), math.floor(maximum)
    assert(maximum >= minimum, "invalid RNG integer range")
    return minimum + math.floor(self:float() * (maximum - minimum + 1))
end

function RNG:chance(probability)
    return self:float() < clamp(tonumber(probability) or 0, 0, 1)
end

function RNG:fork(label)
    local hash = self.state
    local value = tostring(label or "")
    for index = 1, #value do
        hash = (hash * 33 + string.byte(value, index)) % (MODULUS - 1)
    end
    return RNG.new(hash)
end

function RNG:get_state()
    return self.state
end

function RNG:set_state(state)
    self.state = math.floor(math.abs(tonumber(state) or 1)) % (MODULUS - 1) + 1
end

EON.RNG = RNG

-- Climate-driven biome classification.
local Biomes = {
    ocean = { name = "Океан", fertility = 0.35 },
    tundra = { name = "Тундра", fertility = 0.22 },
    boreal_forest = { name = "Хвойный лес", fertility = 0.62 },
    temperate_forest = { name = "Умеренный лес", fertility = 0.82 },
    rainforest = { name = "Влажный лес", fertility = 0.95 },
    grassland = { name = "Степь", fertility = 0.68 },
    savanna = { name = "Саванна", fertility = 0.58 },
    desert = { name = "Пустыня", fertility = 0.12 },
    wetland = { name = "Болота", fertility = 0.90 },
    alpine = { name = "Высокогорье", fertility = 0.30 }
}

local function classify_biome(temperature, moisture, elevation)
    if elevation < 0.18 then return "ocean" end
    if elevation > 0.88 then return "alpine" end
    if temperature < 0.20 then return "tundra" end
    if moisture > 0.82 and temperature > 0.55 then return "rainforest" end
    if moisture > 0.88 then return "wetland" end
    if temperature < 0.38 and moisture > 0.42 then return "boreal_forest" end
    if moisture < 0.16 then return "desert" end
    if temperature > 0.62 and moisture < 0.38 then return "savanna" end
    if moisture > 0.56 then return "temperate_forest" end
    return "grassland"
end

EON.Biomes = Biomes

-- Species are independent populations with heritable traits and directed diets.
local DEFINITIONS = {
    {
        id = "cyanobacteria", name = "Сине-зелёные маты", role = "producer", trophic_level = 1, diet = {},
        habitats = { ocean = 1.00, wetland = 0.85, rainforest = 0.72, grassland = 0.45, desert = 0.22 },
        base_growth = 0.22, base_mortality = 0.025, mutation_rate = 0.0015,
        traits = { thermal_optimum = 0.62, tolerance = 0.72, resilience = 0.70, efficiency = 0.62, mobility = 0.12 }
    },
    {
        id = "spore_fern", name = "Споровый папоротник", role = "producer", trophic_level = 1, diet = {},
        habitats = { boreal_forest = 0.78, temperate_forest = 0.95, rainforest = 1.00, wetland = 0.88, alpine = 0.35 },
        base_growth = 0.16, base_mortality = 0.035, mutation_rate = 0.0015,
        traits = { thermal_optimum = 0.54, tolerance = 0.60, resilience = 0.58, efficiency = 0.70, mobility = 0.08 }
    },
    {
        id = "grazer", name = "Пастбищник", role = "herbivore", trophic_level = 2, diet = { "cyanobacteria", "spore_fern" },
        habitats = { grassland = 1.00, savanna = 0.90, temperate_forest = 0.62, boreal_forest = 0.40, wetland = 0.38 },
        base_growth = 0.12, base_mortality = 0.055, mutation_rate = 0.0018,
        traits = { thermal_optimum = 0.58, tolerance = 0.58, resilience = 0.52, efficiency = 0.56, mobility = 0.46 }
    },
    {
        id = "burrower", name = "Почвенный норник", role = "herbivore", trophic_level = 2, diet = { "spore_fern", "cyanobacteria" },
        habitats = { grassland = 0.82, savanna = 0.88, desert = 0.58, temperate_forest = 0.68, alpine = 0.35 },
        base_growth = 0.10, base_mortality = 0.048, mutation_rate = 0.0018,
        traits = { thermal_optimum = 0.48, tolerance = 0.72, resilience = 0.72, efficiency = 0.48, mobility = 0.30 }
    },
    {
        id = "filter_feeder", name = "Планктонный фильтратор", role = "herbivore", trophic_level = 2, diet = { "cyanobacteria" },
        habitats = { ocean = 1.00, wetland = 0.72, rainforest = 0.28 },
        base_growth = 0.15, base_mortality = 0.065, mutation_rate = 0.0018,
        traits = { thermal_optimum = 0.66, tolerance = 0.62, resilience = 0.46, efficiency = 0.72, mobility = 0.58 }
    },
    {
        id = "stalker", name = "Странник-охотник", role = "predator", trophic_level = 3, diet = { "grazer", "burrower" },
        habitats = { grassland = 0.85, savanna = 1.00, temperate_forest = 0.76, boreal_forest = 0.48, alpine = 0.32 },
        base_growth = 0.085, base_mortality = 0.072, mutation_rate = 0.0020,
        traits = { thermal_optimum = 0.60, tolerance = 0.52, resilience = 0.54, efficiency = 0.62, mobility = 0.66 }
    },
    {
        id = "scavenger", name = "Всеядный падальщик", role = "omnivore", trophic_level = 3, diet = { "grazer", "burrower", "spore_fern" },
        habitats = { ocean = 0.30, tundra = 0.58, boreal_forest = 0.74, temperate_forest = 0.82, rainforest = 0.70, grassland = 0.74, savanna = 0.76, desert = 0.42, wetland = 0.60, alpine = 0.52 },
        base_growth = 0.075, base_mortality = 0.060, mutation_rate = 0.0020,
        traits = { thermal_optimum = 0.50, tolerance = 0.82, resilience = 0.76, efficiency = 0.54, mobility = 0.50 }
    },
    {
        id = "apex", name = "Вершинный хищник", role = "predator", trophic_level = 4, diet = { "stalker", "scavenger", "grazer" },
        habitats = { boreal_forest = 0.70, temperate_forest = 0.82, grassland = 0.72, savanna = 0.78, alpine = 0.66, tundra = 0.50 },
        base_growth = 0.052, base_mortality = 0.082, mutation_rate = 0.0022,
        traits = { thermal_optimum = 0.46, tolerance = 0.60, resilience = 0.64, efficiency = 0.70, mobility = 0.72 }
    }
}

local function suitability(species, region)
    local habitat = species.habitats and species.habitats[region.biome] or 0.05
    local traits = species.traits or {}
    local optimum = traits.thermal_optimum or 0.5
    local tolerance = math.max(0.1, traits.tolerance or 0.5)
    local thermal_fit = clamp(1 - math.abs((region.temperature or 0.5) - optimum) / tolerance, 0.05, 1)
    local moisture_fit = clamp(1 - math.abs((region.moisture or 0.5) - 0.5) * 0.65, 0.25, 1)
    return clamp(habitat * (0.55 + thermal_fit * 0.45) * (0.65 + moisture_fit * 0.35), 0, 1)
end

EON.Species = {
    create = function() return clone(DEFINITIONS) end,
    suitability = suitability
}

local function species_by_id(biosphere)
    local result = {}
    for index = 1, #biosphere.species do result[biosphere.species[index].id] = biosphere.species[index] end
    return result
end

local function map_generate(rng)
    local width, height = 16, 8
    local regions = {}
    for y = 1, height do
        local latitude = math.abs(((y - 0.5) / height) * 2 - 1)
        for x = 1, width do
            local elevation = rng:float()
            local temperature = clamp(1 - latitude * 0.76 - math.max(0, elevation - 0.72) * 0.42 + (rng:float() - 0.5) * 0.14, 0, 1)
            local moisture = clamp(0.48 + (rng:float() - 0.5) * 0.76 + (0.5 - latitude) * 0.12, 0, 1)
            local biome = classify_biome(temperature, moisture, elevation)
            local fertility = clamp(Biomes[biome].fertility * 0.55 + moisture * 0.25 + temperature * 0.20, 0.04, 1)
            local id = (y - 1) * width + x
            local neighbors = {}
            if y > 1 then neighbors[#neighbors + 1] = (y - 2) * width + x end
            if y < height then neighbors[#neighbors + 1] = y * width + x end
            neighbors[#neighbors + 1] = (y - 1) * width + ((x - 2) % width) + 1
            neighbors[#neighbors + 1] = (y - 1) * width + (x % width) + 1
            regions[id] = {
                id = id, x = x, y = y, biome = biome, elevation = elevation,
                temperature = temperature, moisture = moisture, water = moisture,
                fertility = fertility, biomass = 0.20 + fertility * 0.42,
                capacity = 30 + fertility * 70, pollution = 0, neighbors = neighbors
            }
        end
    end
    return { width = width, height = height, regions = regions }
end

local function biosphere_generate(map, rng)
    local species = {}
    for definition_index = 1, #DEFINITIONS do
        local definition = clone(DEFINITIONS[definition_index])
        definition.populations = {}
        definition.migration_in = {}
        definition.migration_out = {}
        definition.lineage_id = definition.id
        definition.generation = 0
        definition.mutation_count = 0
        definition.extinct = false
        definition.mean_fitness = 0
        local total = 0
        for region_index = 1, #map.regions do
            local region = map.regions[region_index]
            local fit = suitability(definition, region)
            local base = definition.role == "producer" and (13 + region.fertility * 12) or (2.2 + region.fertility * 3.2)
            local population = fit >= 0.08 and base * fit * (0.75 + rng:float() * 0.50) or 0
            population = math.floor(population * 100 + 0.5) / 100
            definition.populations[region_index] = population
            definition.migration_in[region_index] = 0
            definition.migration_out[region_index] = 0
            total = total + population
        end
        definition.total_population = total
        species[#species + 1] = definition
    end
    return {
        year = 0, species = species, total_population = 0, living_species = #species,
        biomass_index = 0, migration_total = 0, extinction_log = {}, mutation_log = {},
        statistics_history = {}, last_migration_events = {}
    }
end

local Biosphere = {}

local function push_bounded(list, value, limit)
    list[#list + 1] = value
    while #list > limit do
        table.remove(list, 1)
    end
end

local function record_statistics(map, biosphere)
    local species_populations = {}
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        local population = species.total_population
        if population == nil then
            population = 0
            for region_index = 1, #map.regions do
                population = population + math.max(0, species.populations[region_index] or 0)
            end
        end
        species_populations[species.id] = population
    end

    local snapshot = {
        year = biosphere.year or 0,
        total_population = biosphere.total_population or 0,
        living_species = biosphere.living_species or 0,
        biomass_index = biosphere.biomass_index or 0,
        species_populations = species_populations
    }
    biosphere.statistics_history = biosphere.statistics_history or {}
    local history = biosphere.statistics_history
    if #history > 0 and history[#history].year == snapshot.year then
        history[#history] = snapshot
    else
        push_bounded(history, snapshot, 240)
    end
end

local function species_total(species)
    local total = 0
    for index = 1, #species.populations do total = total + math.max(0, species.populations[index] or 0) end
    return total
end

local function fitness(species, region)
    return suitability(species, region) * (0.72 + (species.traits.resilience or 0.5) * 0.28)
end

local function capacity_for(species, region)
    local fit = fitness(species, region)
    return math.max(0.1, region.capacity * (0.18 + fit * 0.82) * (0.65 + (species.traits.resilience or 0.5) * 0.35))
end

function Biosphere.recalculate(map, biosphere)
    local total, living, producers, capacity_total = 0, 0, 0, 0
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        species.total_population = species_total(species)
        total = total + species.total_population
        if species.total_population >= 0.01 then
            living = living + 1
        elseif not species.extinct and biosphere.year > 0 then
            species.extinct = true
            biosphere.extinction_log[#biosphere.extinction_log + 1] = { year = biosphere.year, species_id = species.id }
        end
        if species.role == "producer" then producers = producers + species.total_population end
    end

    for region_index = 1, #map.regions do
        local region = map.regions[region_index]
        local local_producers = 0
        for species_index = 1, #biosphere.species do
            local species = biosphere.species[species_index]
            if species.role == "producer" then local_producers = local_producers + (species.populations[region_index] or 0) end
        end
        region.biomass = clamp(local_producers / math.max(1, region.capacity * 0.75), 0, 1)
        capacity_total = capacity_total + region.capacity
    end

    biosphere.total_population = total
    biosphere.living_species = living
    biosphere.biomass_index = clamp(producers / math.max(1, capacity_total * 0.50), 0, 1)
end

function Biosphere.migrate(map, biosphere)
    local moved_total = 0
    biosphere.last_migration_events = {}
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        local deltas = {}
        species.migration_in = species.migration_in or {}
        species.migration_out = species.migration_out or {}
        for region_index = 1, #map.regions do
            deltas[region_index] = 0
            species.migration_in[region_index] = 0
            species.migration_out[region_index] = 0
        end
        local mobility = species.traits.mobility or 0

        if mobility > 0 and not species.extinct then
            for region_index = 1, #map.regions do
                local region = map.regions[region_index]
                local population = species.populations[region_index] or 0
                local current_fit = fitness(species, region)
                local current_capacity = capacity_for(species, region)
                if population > 0 and (population > current_capacity * 0.62 or current_fit < 0.28) then
                    local best_index, best_score = nil, current_fit
                    for neighbor_index = 1, #region.neighbors do
                        local target_index = region.neighbors[neighbor_index]
                        local target = map.regions[target_index]
                        local target_capacity = capacity_for(species, target)
                        local target_population = species.populations[target_index] or 0
                        local free = math.max(0, target_capacity - target_population)
                        local score = fitness(species, target) * (0.45 + clamp(free / target_capacity, 0, 1) * 0.55)
                        if target_population < target_capacity and score > best_score + 0.035 then
                            best_index, best_score = target_index, score
                        end
                    end
                    if best_index then
                        local target = map.regions[best_index]
                        local free = math.max(0, capacity_for(species, target) - (species.populations[best_index] or 0))
                        local amount = math.min(population * 0.035 * mobility, free * 0.10)
                        if amount > 0 then
                            deltas[region_index] = deltas[region_index] - amount
                            deltas[best_index] = deltas[best_index] + amount
                            species.migration_out[region_index] = species.migration_out[region_index] + amount
                            species.migration_in[best_index] = species.migration_in[best_index] + amount
                            if #biosphere.last_migration_events < 256 then
                                biosphere.last_migration_events[#biosphere.last_migration_events + 1] = {
                                    species_id = species.id,
                                    from_region = region_index,
                                    to_region = best_index,
                                    amount = amount
                                }
                            end
                            moved_total = moved_total + amount
                        end
                    end
                end
            end
        end

        for region_index = 1, #map.regions do
            species.populations[region_index] = math.max(0, (species.populations[region_index] or 0) + deltas[region_index])
        end
    end
    biosphere.migration_total = moved_total
    return moved_total
end

local function update_producers(map, biosphere)
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        if species.role == "producer" then
            for region_index = 1, #map.regions do
                local region = map.regions[region_index]
                local population = species.populations[region_index] or 0
                local fit = fitness(species, region)
                local capacity = capacity_for(species, region)
                local growth = population * species.base_growth * fit * (1 - population / capacity)
                species.populations[region_index] = clamp(population + growth, 0, capacity)
            end
        end
    end
end

local function apply_predation(map, biosphere, by_id)
    local losses = {}
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        losses[species.id] = {}
        for region_index = 1, #map.regions do losses[species.id][region_index] = 0 end
    end

    for predator_index = 1, #biosphere.species do
        local predator = biosphere.species[predator_index]
        if predator.role ~= "producer" and #predator.diet > 0 then
            for region_index = 1, #map.regions do
                local predator_count = predator.populations[region_index] or 0
                local available = 0
                for diet_index = 1, #predator.diet do
                    local prey = by_id[predator.diet[diet_index]]
                    if prey then available = available + math.max(0, prey.populations[region_index] or 0) end
                end
                if available > 0 and predator_count > 0 then
                    local budget = predator_count * (0.025 + (predator.traits.efficiency or 0.5) * 0.055)
                    local consumed = math.min(available, budget)
                    for diet_index = 1, #predator.diet do
                        local prey = by_id[predator.diet[diet_index]]
                        if prey then
                            local prey_count = math.max(0, prey.populations[region_index] or 0)
                            losses[prey.id][region_index] = losses[prey.id][region_index] + consumed * prey_count / available
                        end
                    end
                end
            end
        end
    end

    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        for region_index = 1, #map.regions do
            species.populations[region_index] = math.max(0, (species.populations[region_index] or 0) - losses[species.id][region_index])
        end
    end
end

local function update_consumers(map, biosphere, by_id)
    local snapshot = {}
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        snapshot[species.id] = {}
        for region_index = 1, #map.regions do snapshot[species.id][region_index] = species.populations[region_index] or 0 end
    end

    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        local fitness_sum = 0
        if species.role ~= "producer" then
            for region_index = 1, #map.regions do
                local region = map.regions[region_index]
                local population = snapshot[species.id][region_index]
                local fit = fitness(species, region)
                fitness_sum = fitness_sum + fit
                local food = 0
                for diet_index = 1, #species.diet do
                    local prey_id = species.diet[diet_index]
                    if by_id[prey_id] then food = food + (snapshot[prey_id][region_index] or 0) end
                end
                local food_factor = clamp(food / (population * 2.0 + 0.5), 0, 1)
                local capacity = capacity_for(species, region)
                local births = population * species.base_growth * fit * food_factor
                local deaths = population * (species.base_mortality + (1 - food_factor) * 0.12 + (1 - fit) * 0.045)
                species.populations[region_index] = clamp(population + births - deaths, 0, capacity)
            end
        else
            for region_index = 1, #map.regions do fitness_sum = fitness_sum + fitness(species, map.regions[region_index]) end
        end
        species.mean_fitness = fitness_sum / #map.regions
    end
end

local function mutate(species, rng, year)
    local names = { "efficiency", "resilience", "mobility", "thermal_optimum", "tolerance" }
    local trait = names[rng:int(1, #names)]
    local old_value = species.traits[trait] or 0.5
    local minimum = trait == "thermal_optimum" and 0 or 0.05
    local new_value = clamp(old_value + (rng:float() - 0.5) * 0.10, minimum, 1)
    local parent_lineage_id = species.lineage_id or species.id
    species.traits[trait] = new_value
    species.generation = (species.generation or 0) + 1
    species.mutation_count = (species.mutation_count or 0) + 1
    species.lineage_id = parent_lineage_id .. "/" .. tostring(species.generation)
    return {
        year = year,
        species_id = species.id,
        trait = trait,
        from = old_value,
        to = new_value,
        generation = species.generation,
        parent_lineage_id = parent_lineage_id,
        lineage_id = species.lineage_id
    }
end

function Biosphere.step(world, rng)
    assert(world and world.planet and world.planet.map and world.planet.biosphere, "world has no biosphere")
    rng = rng or RNG.new((world.meta.seed or 1) + (world.meta.year or 0) + 1)
    local map = world.planet.map
    local biosphere = world.planet.biosphere
    local by_id = species_by_id(biosphere)

    update_producers(map, biosphere)
    apply_predation(map, biosphere, by_id)
    update_consumers(map, biosphere, by_id)
    Biosphere.migrate(map, biosphere)

    local year = (world.meta.year or 0) + 1
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        if not species.extinct and species.total_population > 0.5 and rng:chance(species.mutation_rate or 0.001) then
            biosphere.mutation_log[#biosphere.mutation_log + 1] = mutate(species, rng, year)
        end
    end

    biosphere.year = year
    world.meta.year = year
    if world.calendar then world.calendar.year = year end
    Biosphere.recalculate(map, biosphere)
    record_statistics(map, biosphere)
    world.planet.ecology = world.planet.ecology or {}
    world.planet.ecology.biomass = biosphere.biomass_index
    world.planet.ecology.biodiversity = biosphere.living_species / math.max(1, #biosphere.species)
    return world
end

EON.Biosphere = Biosphere

local WorldGen = {}

function WorldGen.generate(seed)
    seed = tonumber(seed) or 1
    local root = RNG.new(seed)
    local map_rng = root:fork("eon.planet.map.v2")
    local biosphere_rng = root:fork("eon.planet.biosphere.v2")
    local map = map_generate(map_rng)
    local biosphere = biosphere_generate(map, biosphere_rng)

    local world = {
        meta = { version = "0.2.0", schema_version = 2, seed = seed, year = 0 },
        planet = { map = map, biosphere = biosphere, ecology = { biomass = 0, biodiversity = 1 } },
        civilization = { population = 0, knowledge = 0, era_name = "Доисторическая эпоха", social = { stability = 0.5 } },
        creator = { influence = 0, intervention_level = "medium" },
        calendar = { year = 0 },
        history = {},
        rng_states = { map = map_rng:get_state(), biosphere = biosphere_rng:get_state() }
    }
    Biosphere.recalculate(map, biosphere)
    world.planet.ecology.biomass = biosphere.biomass_index
    world.planet.ecology.biodiversity = biosphere.living_species / #biosphere.species
    record_statistics(map, biosphere)
    return world
end

EON.WorldGen = WorldGen

local Save = {}
local DEFAULT_SLOT = "eon_world"

function Save.migrate(world)
    if type(world) ~= "table" or type(world.meta) ~= "table" or type(world.planet) ~= "table" then
        return nil, "invalid_world_structure"
    end
    local schema = tonumber(world.meta.schema_version) or 1
    if schema > 2 then return nil, "unsupported_save_schema_" .. tostring(schema) end

    if not world.planet.map or not world.planet.biosphere then
        local seed = tonumber(world.meta.seed) or 1
        local map_rng = RNG.new(seed):fork("eon.planet.map.v2")
        local biosphere_rng = RNG.new(seed):fork("eon.planet.biosphere.v2")
        if not world.planet.map then world.planet.map = map_generate(map_rng) end
        if not world.planet.biosphere then world.planet.biosphere = biosphere_generate(world.planet.map, biosphere_rng) end
        world.rng_states = world.rng_states or {}
        world.rng_states.map = world.rng_states.map or map_rng:get_state()
        world.rng_states.biosphere = world.rng_states.biosphere or biosphere_rng:get_state()
    end

    world.meta.schema_version = 2
    world.meta.version = world.meta.version or "0.2.0"
    world.meta.year = tonumber(world.meta.year) or (world.calendar and tonumber(world.calendar.year)) or 0
    world.rng_states = world.rng_states or {}
    world.planet.ecology = world.planet.ecology or {}

    local biosphere = world.planet.biosphere
    biosphere.year = tonumber(world.meta.year) or tonumber(biosphere.year) or 0
    biosphere.statistics_history = biosphere.statistics_history or {}
    biosphere.last_migration_events = biosphere.last_migration_events or {}
    biosphere.mutation_log = biosphere.mutation_log or {}
    biosphere.extinction_log = biosphere.extinction_log or {}
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        species.generation = tonumber(species.generation) or 0
        species.mutation_count = tonumber(species.mutation_count) or 0
        species.lineage_id = species.lineage_id or species.id
        species.migration_in = species.migration_in or {}
        species.migration_out = species.migration_out or {}
        for region_index = 1, #world.planet.map.regions do
            species.migration_in[region_index] = tonumber(species.migration_in[region_index]) or 0
            species.migration_out[region_index] = tonumber(species.migration_out[region_index]) or 0
        end
    end

    Biosphere.recalculate(world.planet.map, biosphere)
    if #biosphere.statistics_history == 0 then
        record_statistics(world.planet.map, biosphere)
    end
    world.planet.ecology.biomass = biosphere.biomass_index
    world.planet.ecology.biodiversity = world.planet.biosphere.living_species / math.max(1, #world.planet.biosphere.species)
    return world
end

function Save.save(world, slot)
    if not sys or not sys.save then return false, "defold_sys_save_unavailable" end
    local migrated, reason = Save.migrate(world)
    if not migrated then return false, reason end
    local ok, err = sys.save(slot or DEFAULT_SLOT, migrated)
    if ok == false then return false, err or "save_failed" end
    return true
end

function Save.load(slot)
    if not sys or not sys.load then return nil, "defold_sys_load_unavailable" end
    local world = sys.load(slot or DEFAULT_SLOT)
    if not world then return nil, "save_not_found" end
    return Save.migrate(world)
end

EON.Save = Save

return EON
