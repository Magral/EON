local EON = {}
local SpeciesFit = require "scripts.species_habitat_fit"
local Tidal = require "scripts.kalduzh_tidal_stress"
local ShaornWater = require "scripts.shaorn_origin_water"
local ShaornWatch = require "scripts.shaorn_precursor_watch"
local ShaornCrossing = require "scripts.shaorn_crossing"
EON.ShaornWater = ShaornWater
EON.ShaornCrossing = ShaornCrossing
local TidalSurvey = require "scripts.kalduzh_tidal_survey"
local DarkMats = require "scripts.kalduzh_dark_mats"
local KalduzhSupply = require "scripts.kalduzh_settlement_supply"
local KalduzhReserve = require "scripts.kalduzh_reserve"
local Cohort = require "scripts.local_nornik_cohort"
local Ecology = require "scripts.ecology"
EON.Ecology = Ecology
local Civilization = require "scripts.civilization"
EON.Civilization = Civilization
local Figures = require "scripts.figures"
EON.Figures = Figures
local FiguresWork = require "scripts.figures_work"
EON.FiguresWork = FiguresWork
local Politics = require "scripts.politics"
EON.Politics = Politics
local Situations = require "scripts.situation_runtime"
EON.Situations = Situations
local Creator = require "scripts.creator"
EON.Creator = Creator
local Technology = require "scripts.technology"
EON.Technology = Technology
local Projects = require "scripts.strategic_projects"
local Passages = require "scripts.passage_contracts"
local Science = require "scripts.science"
EON.Science = Science
local SettlementNeeds = require "scripts.settlement_needs"
local Chronicle = require "scripts.chronicle"
EON.Chronicle = Chronicle
local Planetary = require "scripts.planetary"
EON.Planetary = Planetary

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
    state = tonumber(state)
    assert(state and state >= 1 and state < MODULUS and state == math.floor(state),
        "invalid RNG state")
    self.state = state
end

function RNG.for_biosphere(world)
    local rng = RNG.new(world.meta.seed)
    local state = world.rng_states and tonumber(world.rng_states.biosphere)
    if state and state >= 1 and state < MODULUS and state == math.floor(state) then
        rng:set_state(state)
    end
    return rng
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

local function classify_biome(temperature, moisture, elevation, ocean_threshold)
    if elevation < (ocean_threshold or 0.18) then return "ocean" end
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

local Climate = {}

Climate.SEASONS = {
    { id = "spring", name = "Весна" },
    { id = "summer", name = "Лето" },
    { id = "autumn", name = "Осень" },
    { id = "winter", name = "Зима" }
}

local SEASON_TEMPERATURE = { -0.015, 0.075, -0.005, -0.090 }
local SEASON_MOISTURE = { 0.025, -0.040, 0.055, -0.030 }

local function append_limited(list, value, limit)
    list[#list + 1] = value
    while #list > limit do table.remove(list, 1) end
end

function Climate.season_name(index)
    local season = Climate.SEASONS[clamp(math.floor(tonumber(index) or 1), 1, 4)]
    return season and season.name or "Весна"
end

function Climate.initialize(world)
    if not world or not world.planet or not world.planet.map then return nil end
    local climate = world.planet.climate
    if type(climate) ~= "table" then
        climate = {}
        world.planet.climate = climate
    end

    local seed = tonumber(world.meta and world.meta.seed) or 1
    climate.year = tonumber(climate.year) or tonumber(world.meta and world.meta.year) or 0
    climate.season_index = clamp(math.floor(tonumber(climate.season_index) or 1), 1, 4)
    climate.current_season_index = clamp(math.floor(tonumber(climate.current_season_index) or climate.season_index), 1, 4)
    climate.season = climate.season or Climate.season_name(climate.current_season_index)
    climate.phase = tonumber(climate.phase) or ((math.abs(seed) % 997) / 997) * math.pi * 2
    climate.cycle_period = math.max(24, tonumber(climate.cycle_period) or (48 + math.abs(seed) % 33))
    climate.warming_offset = tonumber(climate.warming_offset) or 0
    climate.moisture_offset = tonumber(climate.moisture_offset) or 0
    climate.global_temperature_anomaly = tonumber(climate.global_temperature_anomaly) or 0
    climate.global_moisture_anomaly = tonumber(climate.global_moisture_anomaly) or 0
    climate.cooling_years = math.max(0, math.floor(tonumber(climate.cooling_years) or 0))
    climate.cooling_strength = tonumber(climate.cooling_strength) or 0
    climate.biome_change_log = climate.biome_change_log or {}
    climate.disaster_log = climate.disaster_log or {}
    climate.event_sequence = tonumber(climate.event_sequence) or 0

    local regions = world.planet.map.regions or {}
    for index = 1, #regions do
        local region = regions[index]
        region.base_temperature = tonumber(region.base_temperature) or tonumber(region.temperature) or 0.5
        region.base_moisture = tonumber(region.base_moisture) or tonumber(region.moisture) or 0.5
        region.climate_mean_temperature = tonumber(region.climate_mean_temperature) or region.base_temperature
        region.climate_mean_moisture = tonumber(region.climate_mean_moisture) or region.base_moisture
        region.base_fertility = tonumber(region.base_fertility) or tonumber(region.fertility) or 0.5
        region.biome_candidate = region.biome_candidate or region.biome
        region.biome_candidate_years = math.max(0, math.floor(tonumber(region.biome_candidate_years) or 0))
        region.disturbance = clamp(tonumber(region.disturbance) or 0, 0, 1)
        region.competition_pressure = clamp(tonumber(region.competition_pressure) or 0, 0, 4)
        region.disaster_type = region.disaster_type
        region.biome_transition = region.biome_transition
    end
    return climate
end

local function orbit_light(orbit, year)
    local phase = orbit.phase + year / orbit.period * math.pi * 2
    return clamp(orbit.mean + orbit.amplitude * math.cos(phase), 0.04, 1)
end

function Climate.begin_year(world, year)
    local climate = Climate.initialize(world)
    if not climate then return end
    year = tonumber(year) or ((world.meta and world.meta.year or 0) + 1)

    -- V3 planetary forcing is derived from the saved profile on every annual step.
    -- Legacy worlds without a profile keep their historical climate coefficients.
    local profile = world.planet.profile
    local greenhouse = profile and (0.75 + profile.atmosphere_density * profile.greenhouse_strength * 0.50) or 1
    local orbital_transmission = profile and
        (1 - profile.atmosphere_density * 0.18) * (1 - profile.greenhouse_strength * 0.22) or 1
    local hydrology = profile and (0.65 + profile.water_inventory * 0.70) or 1

    local phase = ((year + climate.phase) / climate.cycle_period) * math.pi * 2
    local cooling = climate.cooling_years > 0 and climate.cooling_strength or 0
    if climate.orbit then
        climate.insolation = orbit_light(climate.orbit, year)
        cooling = cooling + (1 - climate.insolation) * 0.16 * orbital_transmission
    end
    local temperature_anomaly =
        math.sin(phase) * 0.035 +
        math.sin(phase * 0.37 + climate.phase * 0.21) * 0.018 +
        (climate.warming_offset + (climate.civilization_warming or 0)) * greenhouse - cooling
    local moisture_anomaly =
        (math.cos(phase * 0.83 + climate.phase * 0.13) * 0.035 + climate.moisture_offset) * hydrology

    climate.global_temperature_anomaly = clamp(temperature_anomaly, -0.45, 0.45)
    climate.global_moisture_anomaly = clamp(moisture_anomaly, -0.40, 0.40)
    climate.year = year

    local map = world.planet.map
    for index = 1, #map.regions do
        local region = map.regions[index]
        local latitude = math.abs(((region.y - 0.5) / map.height) * 2 - 1)
        local elevation_factor = 0.82 + (region.elevation or 0.5) * 0.18
        local moisture_factor = 0.75 + latitude * 0.25
        region.climate_mean_temperature = clamp(
            region.base_temperature + climate.global_temperature_anomaly * elevation_factor, 0, 1)
        region.climate_mean_moisture = clamp(
            region.base_moisture + climate.global_moisture_anomaly * moisture_factor, 0, 1)

        local candidate = classify_biome(
            region.climate_mean_temperature,
            region.climate_mean_moisture,
            region.elevation or 0.5,
            region.ocean_threshold
        )
        if candidate == region.biome then
            region.biome_candidate = candidate
            region.biome_candidate_years = 0
        elseif candidate == region.biome_candidate then
            region.biome_candidate_years = region.biome_candidate_years + 1
        else
            region.biome_candidate = candidate
            region.biome_candidate_years = 1
        end

        if candidate ~= region.biome and region.biome_candidate_years >= 3 then
            local previous = region.biome
            region.biome = candidate
            region.biome_candidate_years = 0
            region.biome_transition = {
                from = previous,
                to = candidate,
                progress = 0,
                year = year
            }
            append_limited(climate.biome_change_log, {
                year = year,
                region_id = region.id,
                from = previous,
                to = candidate,
                temperature = region.climate_mean_temperature,
                moisture = region.climate_mean_moisture
            }, 128)
        end

        local biome_data = Biomes[region.biome] or Biomes.grassland
        local target_fertility = clamp(
            biome_data.fertility * 0.55 +
            region.climate_mean_moisture * 0.25 +
            region.climate_mean_temperature * 0.20,
            0.04, 1
        )
        region.base_fertility = target_fertility
        region.fertility = clamp(
            (region.fertility or target_fertility) +
            (target_fertility - (region.fertility or target_fertility)) * 0.10,
            0.04, 1
        )
        region.capacity = 30 + region.fertility * 70
    end

    if climate.cooling_years > 0 then
        climate.cooling_years = climate.cooling_years - 1
        if climate.cooling_years == 0 then climate.cooling_strength = 0 end
    end
end

function Climate.apply_season(world, season_index)
    local climate = Climate.initialize(world)
    if not climate then return end
    season_index = clamp(math.floor(tonumber(season_index) or 1), 1, 4)
    climate.current_season_index = season_index
    climate.season = Climate.season_name(season_index)

    local map = world.planet.map
    local profile = world.planet.profile
    local atmospheric_buffer = profile and
        (1 - profile.atmosphere_density * 0.12 - profile.greenhouse_strength * 0.08) or 1
    local hydrology = profile and (0.70 + profile.water_inventory * 0.60) or 1
    for index = 1, #map.regions do
        local region = map.regions[index]
        local latitude = math.abs(((region.y - 0.5) / map.height) * 2 - 1)
        local coastal = false
        if profile then
            for neighbor_index = 1, #(region.neighbors or {}) do
                local neighbor = map.regions[region.neighbors[neighbor_index]]
                if neighbor and neighbor.biome == "ocean" then coastal = true; break end
            end
        end
        local seasonal_strength = 0.25 + latitude * 0.90
        if profile then
            seasonal_strength = seasonal_strength * atmospheric_buffer *
                (0.90 + (region.elevation or 0.5) * 0.20) * (coastal and 0.82 or 1)
        end
        region.temperature = clamp(
            region.climate_mean_temperature + SEASON_TEMPERATURE[season_index] * seasonal_strength, 0, 1)
        region.moisture = clamp(
            region.climate_mean_moisture + SEASON_MOISTURE[season_index] * (0.50 + latitude * 0.70) *
                (profile and hydrology * (coastal and 1.12 or 1) or 1), 0, 1)
        region.water = region.moisture
        region.seasonal_temperature = region.temperature
        region.seasonal_moisture = region.moisture

        if region.biome_transition then
            region.biome_transition.progress = clamp((region.biome_transition.progress or 0) + 0.25, 0, 1)
            if region.biome_transition.progress >= 1 then region.biome_transition = nil end
        end

        if region.disturbance > 0 then
            region.disturbance = math.max(0, region.disturbance - 0.012)
        end
        if region.base_fertility then
            region.fertility = clamp(
                (region.fertility or region.base_fertility) +
                (region.base_fertility - (region.fertility or region.base_fertility)) * 0.012,
                0.04, 1
            )
            region.capacity = 30 + region.fertility * 70
        end
    end
end

EON.Climate = Climate

-- Species are independent populations with heritable traits and directed diets.
local DEFINITIONS = {
    {
        id = "cyanobacteria", name = "Сине-зелёные маты", role = "producer", trophic_level = 1, diet = {},
        habitats = { ocean = 1.00, wetland = 0.85, rainforest = 0.72, grassland = 0.45, desert = 0.22 },
        base_growth = 0.22, base_mortality = 0.025, mutation_rate = 0.0015,
        traits = { thermal_optimum = 0.62, moisture_optimum = 0.70, tolerance = 0.72, resilience = 0.70, efficiency = 0.62, mobility = 0.12, communication = 0.18, memory = 0.28, learning = 0.16, sociality = 0.62, manipulation = 0.34, senses = 0.22 }
    },
    {
        id = "spore_fern", name = "Споровый папоротник", role = "producer", trophic_level = 1, diet = {},
        habitats = { boreal_forest = 0.78, temperate_forest = 0.95, rainforest = 1.00, wetland = 0.88, alpine = 0.35 },
        base_growth = 0.16, base_mortality = 0.035, mutation_rate = 0.0015,
        traits = { thermal_optimum = 0.54, moisture_optimum = 0.68, tolerance = 0.60, resilience = 0.58, efficiency = 0.70, mobility = 0.08, communication = 0.22, memory = 0.34, learning = 0.20, sociality = 0.48, manipulation = 0.46, senses = 0.32 }
    },
    {
        id = "grazer", name = "Пастбищник", role = "herbivore", trophic_level = 2, diet = { "cyanobacteria", "spore_fern" },
        habitats = { grassland = 1.00, savanna = 0.90, temperate_forest = 0.62, boreal_forest = 0.40, wetland = 0.38 },
        base_growth = 0.12, base_mortality = 0.055, mutation_rate = 0.0018,
        traits = { thermal_optimum = 0.58, moisture_optimum = 0.48, tolerance = 0.58, resilience = 0.52, efficiency = 0.56, mobility = 0.46, communication = 0.38, memory = 0.42, learning = 0.34, sociality = 0.62, manipulation = 0.16, senses = 0.58 }
    },
    {
        id = "burrower", name = "Почвенный норник", role = "herbivore", trophic_level = 2, diet = { "spore_fern", "cyanobacteria" },
        habitats = { grassland = 0.82, savanna = 0.88, desert = 0.58, temperate_forest = 0.68, alpine = 0.35 },
        base_growth = 0.10, base_mortality = 0.048, mutation_rate = 0.0018,
        traits = { thermal_optimum = 0.48, moisture_optimum = 0.40, tolerance = 0.72, resilience = 0.72, efficiency = 0.48, mobility = 0.30, communication = 0.24, memory = 0.52, learning = 0.27, sociality = 0.38, manipulation = 0.24, senses = 0.62 }
    },
    {
        id = "filter_feeder", name = "Планктонный фильтратор", role = "herbivore", trophic_level = 2, diet = { "cyanobacteria" },
        habitats = { ocean = 1.00, wetland = 0.72, rainforest = 0.28 },
        base_growth = 0.15, base_mortality = 0.065, mutation_rate = 0.0018,
        traits = { thermal_optimum = 0.66, moisture_optimum = 0.72, tolerance = 0.62, resilience = 0.46, efficiency = 0.72, mobility = 0.58, communication = 0.30, memory = 0.28, learning = 0.25, sociality = 0.74, manipulation = 0.10, senses = 0.48 }
    },
    {
        id = "stalker", name = "Странник-охотник", role = "predator", trophic_level = 3, diet = { "grazer", "burrower" },
        habitats = { grassland = 0.85, savanna = 1.00, temperate_forest = 0.76, boreal_forest = 0.48, alpine = 0.32 },
        base_growth = 0.085, base_mortality = 0.072, mutation_rate = 0.0020,
        traits = { thermal_optimum = 0.60, moisture_optimum = 0.43, tolerance = 0.52, resilience = 0.54, efficiency = 0.62, mobility = 0.66, communication = 0.32, memory = 0.60, learning = 0.48, sociality = 0.24, manipulation = 0.18, senses = 0.82 }
    },
    {
        id = "scavenger", name = "Всеядный падальщик", role = "omnivore", trophic_level = 3, diet = { "grazer", "burrower", "spore_fern" },
        habitats = { ocean = 0.30, tundra = 0.58, boreal_forest = 0.74, temperate_forest = 0.82, rainforest = 0.70, grassland = 0.74, savanna = 0.76, desert = 0.42, wetland = 0.60, alpine = 0.52 },
        base_growth = 0.075, base_mortality = 0.060, mutation_rate = 0.0020,
        traits = { thermal_optimum = 0.50, moisture_optimum = 0.52, tolerance = 0.82, resilience = 0.76, efficiency = 0.54, mobility = 0.50, communication = 0.54, memory = 0.57, learning = 0.55, sociality = 0.60, manipulation = 0.38, senses = 0.60 }
    },
    {
        id = "apex", name = "Вершинный хищник", role = "predator", trophic_level = 4, diet = { "stalker", "scavenger", "grazer" },
        habitats = { boreal_forest = 0.70, temperate_forest = 0.82, grassland = 0.72, savanna = 0.78, alpine = 0.66, tundra = 0.50 },
        base_growth = 0.052, base_mortality = 0.082, mutation_rate = 0.0022,
        traits = { thermal_optimum = 0.46, moisture_optimum = 0.45, tolerance = 0.60, resilience = 0.64, efficiency = 0.70, mobility = 0.72, communication = 0.42, memory = 0.61, learning = 0.47, sociality = 0.39, manipulation = 0.21, senses = 0.88 }
    }
}

local suitability = SpeciesFit.suitability

EON.Species = {
    create = function() return clone(DEFINITIONS) end,
    suitability = suitability
}

local function species_by_id(biosphere)
    local result = {}
    for index = 1, #biosphere.species do result[biosphere.species[index].id] = biosphere.species[index] end
    return result
end

local function generate_planet_profile(rng)
    return {
        version = 1,
        water_inventory = 0.30 + rng:float() * 0.40,
        geological_activity = 0.15 + rng:float() * 0.70,
        insolation = 0.65 + rng:float() * 0.25,
        atmosphere_density = 0.45 + rng:float() * 0.45,
        greenhouse_strength = 0.20 + rng:float() * 0.60
    }
end

local function map_generate(rng, profile)
    local width, height = 16, 8
    local regions = {}
    local elevation = {}
    local ocean_threshold = profile and clamp(0.37 + profile.water_inventory * 0.12, 0.40, 0.46) or 0.40
    local elevation_scale = profile and (2.45 + profile.geological_activity * 0.55) or 2.75
    local temperature_adjustment = profile and
        (profile.insolation - 0.775) * 0.16 +
        (profile.atmosphere_density * profile.greenhouse_strength - 0.405) * 0.12 or 0
    local moisture_adjustment = profile and
        (profile.water_inventory - 0.50) * 0.18 + (profile.atmosphere_density - 0.675) * 0.05 or 0
    for index = 1, width * height do elevation[index] = rng:float() end

    -- Smooth neighbouring plate heights into connected seas and continents.
    -- Longitude wraps around the planet; latitude reflects at both poles.
    for pass = 1, 3 do
        local smoothed = {}
        for y = 1, height do
            for x = 1, width do
                local id = (y - 1) * width + x
                local west = (y - 1) * width + ((x - 2) % width) + 1
                local east = (y - 1) * width + (x % width) + 1
                local north = y > 1 and id - width or id
                local south = y < height and id + width or id
                smoothed[id] = (elevation[id] * 2 + elevation[west] + elevation[east] +
                    elevation[north] + elevation[south]) / 6
            end
        end
        elevation = smoothed
    end

    for y = 1, height do
        local latitude = math.abs(((y - 0.5) / height) * 2 - 1)
        for x = 1, width do
            local id = (y - 1) * width + x
            local height_noise = (rng:float() - 0.5) * 0.045
            local height_value = clamp(0.5 + (elevation[id] - 0.5) * elevation_scale + height_noise, 0, 1)
            local temperature = clamp(1 - latitude * 0.76 - math.max(0, height_value - 0.72) * 0.42 +
                (rng:float() - 0.5) * 0.14 + temperature_adjustment, 0, 1)
            local moisture = clamp(0.48 + (rng:float() - 0.5) * 0.76 +
                (0.5 - latitude) * 0.12 + moisture_adjustment, 0, 1)
            local biome = classify_biome(temperature, moisture, height_value, ocean_threshold)
            local fertility = clamp(Biomes[biome].fertility * 0.55 + moisture * 0.25 + temperature * 0.20, 0.04, 1)
            local neighbors = {}
            if y > 1 then neighbors[#neighbors + 1] = id - width end
            if y < height then neighbors[#neighbors + 1] = id + width end
            neighbors[#neighbors + 1] = (y - 1) * width + ((x - 2) % width) + 1
            neighbors[#neighbors + 1] = (y - 1) * width + (x % width) + 1
            regions[id] = {
                id = id, x = x, y = y, biome = biome, elevation = height_value, ocean_threshold = ocean_threshold,
                temperature = temperature, moisture = moisture, water = moisture,
                base_temperature = temperature, base_moisture = moisture,
                climate_mean_temperature = temperature, climate_mean_moisture = moisture,
                fertility = fertility, base_fertility = fertility,
                biomass = 0.20 + fertility * 0.42,
                capacity = 30 + fertility * 70, pollution = 0, disturbance = 0,
                biome_candidate = biome, biome_candidate_years = 0, neighbors = neighbors,
                geological_activity = profile and clamp(profile.geological_activity *
                    (0.55 + height_value * 0.45), 0, 1) or nil
            }
        end
    end
    return { width = width, height = height, regions = regions }
end

local function biosphere_generate(map, rng, initial_light)
    local species = {}
    local abundance = initial_light and clamp((initial_light - 0.12) / 0.78, 0.05, 1) or 1
    for definition_index = 1, #DEFINITIONS do
        local definition = clone(DEFINITIONS[definition_index])
        definition.populations = {}
        definition.migration_in = {}
        definition.migration_out = {}
        definition.lineage_id = definition.id
        definition.founder_traits = clone(definition.traits)
        definition.parent_species_id = nil
        definition.parent_lineage_id = nil
        definition.origin_year = 0
        definition.generation = 0
        definition.mutation_count = 0
        definition.adaptation_count = 0
        definition.speciation_count = 0
        definition.speciation_cooldown = 0
        definition.competition_index = 0
        definition.extinct = false
        definition.mean_fitness = 0
        local total = 0
        for region_index = 1, #map.regions do
            local region = map.regions[region_index]
            local fit = suitability(definition, region)
            local base = definition.role == "producer" and (13 + region.fertility * 12) or (2.2 + region.fertility * 3.2)
            local population = fit >= 0.08 and base * fit * (0.75 + rng:float() * 0.50) or 0
            population = math.floor(population * abundance * 100 + 0.5) / 100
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
        statistics_history = {}, last_migration_events = {}, climate_snapshot = {}, migration_event_sequence = 0,
        species_sequence = #species, initial_species_count = #species, peak_living_species = #species,
        speciation_log = {}, recovery_state = {
            active = false, intensity = 0, progress = 0, crisis_count = 0,
            recovery_years = 0, last_extinction_count = 0, events = {}
        }
    }
end

local Biosphere = {}

local function ensure_recovery_state(biosphere)
    local state = biosphere.recovery_state
    if type(state) ~= "table" then state = {}; biosphere.recovery_state = state end
    state.active = state.active == true
    state.intensity = clamp(tonumber(state.intensity) or 0, 0, 1)
    state.progress = clamp(tonumber(state.progress) or 0, 0, 1)
    state.crisis_count = math.max(0, math.floor(tonumber(state.crisis_count) or 0))
    state.recovery_years = math.max(0, math.floor(tonumber(state.recovery_years) or 0))
    state.last_extinction_count = math.max(0, math.floor(tonumber(state.last_extinction_count) or 0))
    state.events = state.events or {}
    return state
end

function Biosphere.begin_recovery(world, cause, severity, extinct_count)
    if not world or not world.planet or not world.planet.biosphere then return nil end
    local biosphere = world.planet.biosphere
    biosphere.extinction_log = biosphere.extinction_log or {}
    local state = ensure_recovery_state(biosphere)
    severity = clamp(tonumber(severity) or 0.5, 0, 1)
    extinct_count = math.max(0, math.floor(tonumber(extinct_count) or 0))
    state.active = true
    state.intensity = math.max(state.intensity, clamp(0.22 + severity * 0.48 + extinct_count * 0.08, 0.2, 1))
    state.progress = 0
    state.recovery_years = 0
    state.crisis_year = tonumber(world.meta and world.meta.year) or 0
    state.crisis_count = state.crisis_count + 1
    state.last_extinction_count = #biosphere.extinction_log
    state.events[#state.events + 1] = {
        year = state.crisis_year,
        cause = tostring(cause or "экологический кризис"),
        severity = severity,
        extinct_species = extinct_count,
        living_species = biosphere.living_species or 0
    }
    while #state.events > 32 do table.remove(state.events, 1) end
    world.planet.ecology = world.planet.ecology or {}
    world.planet.ecology.recovery = state.progress
    world.planet.ecology.recovery_active = true
    return state
end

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
        climate_temperature = biosphere.climate_snapshot and biosphere.climate_snapshot.temperature or 0,
        climate_moisture = biosphere.climate_snapshot and biosphere.climate_snapshot.moisture or 0,
        disaster_count = biosphere.climate_snapshot and biosphere.climate_snapshot.disaster_count or 0,
        extinction_count = #biosphere.extinction_log,
        speciation_count = #((biosphere.speciation_log) or {}),
        recovery_progress = biosphere.recovery_state and biosphere.recovery_state.progress or 0,
        disease_pressure = biosphere.interactions and biosphere.interactions.disease or 0,
        parasite_pressure = biosphere.interactions and biosphere.interactions.parasites or 0,
        symbiosis = biosphere.interactions and biosphere.interactions.symbiosis or 0,
        niche_pressure = biosphere.interactions and biosphere.interactions.niche_pressure or 0,
        diet_changes = biosphere.interactions and biosphere.interactions.diet_changes or 0,
        civilization_population = biosphere.civilization_population or 0,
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

local fitness = SpeciesFit.fitness

local function diet_overlap(a, b)
    if a.role == "producer" or b.role == "producer" then
        return a.role == b.role and 1 or 0
    end
    if a.trophic_level ~= b.trophic_level or #a.diet == 0 or #b.diet == 0 then return 0 end
    local common = 0
    for index = 1, #a.diet do
        for other_index = 1, #b.diet do
            if a.diet[index] == b.diet[other_index] then common = common + 1; break end
        end
    end
    return common / math.max(#a.diet, #b.diet)
end

local function active_species_by_region(species_list, region_count, snapshot)
    local result = {}
    for region_index = 1, region_count do
        result[region_index] = {}
        for species_index = 1, #species_list do
            local species = species_list[species_index]
            local population = snapshot and snapshot[species.id] and snapshot[species.id][region_index]
                or species.populations[region_index] or 0
            if not species.extinct and population > 0.05 then
                result[region_index][#result[region_index] + 1] = species
            end
        end
    end
    return result
end

local function competition_pressure_for(species, region_index, species_list, snapshot, capacity)
    local pressure = 0
    capacity = math.max(1, capacity or 1)
    for index = 1, #species_list do
        local other = species_list[index]
        if other.id ~= species.id then
            local overlap = diet_overlap(species, other) * Ecology.niche_overlap(species, other)
            if overlap > 0 then
                local population = snapshot and snapshot[other.id] and snapshot[other.id][region_index]
                    or other.populations[region_index] or 0
                pressure = pressure + population / capacity * overlap *
                    (0.65 + (other.traits.efficiency or 0.5) * 0.35)
            end
        end
    end
    return math.max(0, pressure)
end

local function capacity_for(species, region)
    local fit = fitness(species, region)
    return math.max(0.1, region.capacity * (0.18 + fit * 0.82) * (0.65 + (species.traits.resilience or 0.5) * 0.35))
end

function Biosphere.recalculate(map, biosphere)
    local total, living, producers, capacity_total = 0, 0, 0, 0
    biosphere.extinction_log = biosphere.extinction_log or {}
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        if species.extinct then
            for region_index = 1, #map.regions do species.populations[region_index] = 0 end
            species.total_population = 0
        else
            species.total_population = species_total(species)
            if species.total_population < 0.01 and biosphere.year > 0 then
                species.extinct = true
                species.total_population = 0
                for region_index = 1, #map.regions do species.populations[region_index] = 0 end
                biosphere.extinction_log[#biosphere.extinction_log + 1] = {
                    year = biosphere.year,
                    species_id = species.id
                }
            end
        end
        total = total + species.total_population
        if species.total_population >= 0.01 and not species.extinct then living = living + 1 end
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
        region.competition_pressure = clamp(tonumber(region.competition_pressure) or 0, 0, 4)
        capacity_total = capacity_total + region.capacity
    end

    biosphere.total_population = total
    biosphere.living_species = living
    biosphere.peak_living_species = math.max(tonumber(biosphere.peak_living_species) or living, living)
    biosphere.biomass_index = clamp(producers / math.max(1, capacity_total * 0.50), 0, 1)
end


local Disasters = {}

local DISASTER_PROFILES = {
    drought = { impact = 0.50, producer = 1.35, fertility = 0.12 },
    heatwave = { impact = 0.43, producer = 1.12, fertility = 0.07 },
    cold_snap = { impact = 0.48, producer = 0.92, fertility = 0.06 },
    flood = { impact = 0.39, producer = 0.88, fertility = 0.05 },
    wildfire = { impact = 0.56, producer = 1.48, fertility = 0.16 },
    storm = { impact = 0.31, producer = 0.95, fertility = 0.04 },
    volcanic_winter = { impact = 0.54, producer = 1.25, fertility = 0.10 }
}

local function disaster_susceptibility(kind, species, region, profile)
    local resilience = clamp(tonumber(species.traits.resilience) or 0.5, 0, 1)
    local sensitivity = profile.impact * (1.15 - resilience * 0.45)
    if species.role == "producer" then sensitivity = sensitivity * profile.producer end

    if kind == "cold_snap" or kind == "volcanic_winter" then
        local optimum = tonumber(species.traits.thermal_optimum) or 0.5
        sensitivity = sensitivity * clamp(1.25 - optimum * 0.65, 0.45, 1.25)
    elseif kind == "heatwave" then
        local optimum = tonumber(species.traits.thermal_optimum) or 0.5
        sensitivity = sensitivity * clamp(1.20 - optimum * 0.55, 0.50, 1.20)
    elseif kind == "wildfire" then
        local habitat = species.habitats and (species.habitats[region.biome] or 0) or 0
        sensitivity = sensitivity * (0.72 + habitat * 0.55)
    elseif kind == "flood" and (region.biome == "ocean" or region.biome == "wetland") then
        sensitivity = sensitivity * 0.55
    end
    return clamp(sensitivity, 0, 1.35)
end

function Disasters.trigger(world, kind, region_indices, severity)
    assert(world and world.planet and world.planet.map and world.planet.biosphere, "world has no biosphere")
    local profile = DISASTER_PROFILES[kind]
    if not profile then return nil, "unknown_disaster_" .. tostring(kind) end

    local map = world.planet.map
    local biosphere = world.planet.biosphere
    local climate = Climate.initialize(world)
    severity = clamp(tonumber(severity) or 0.2, 0, 1)
    if severity <= 0 then return nil, "invalid_disaster_severity" end

    if type(region_indices) == "number" then region_indices = { region_indices } end
    if type(region_indices) ~= "table" then
        region_indices = {}
        if kind == "volcanic_winter" then
            for index = 1, #map.regions do region_indices[#region_indices + 1] = index end
        else
            region_indices[1] = 1
        end
    end

    local selected, selected_lookup = {}, {}
    for index = 1, #region_indices do
        local region_index = math.floor(tonumber(region_indices[index]) or 0)
        if map.regions[region_index] and not selected_lookup[region_index] then
            selected_lookup[region_index] = true
            selected[#selected + 1] = region_index
        end
    end
    if #selected == 0 then return nil, "disaster_has_no_valid_regions" end

    local before = {}
    for index = 1, #biosphere.species do
        local species = biosphere.species[index]
        before[species.id] = species.extinct == true
    end

    local event = {
        id = climate.event_sequence + 1,
        year = tonumber(world.meta.year) or 0,
        kind = kind,
        severity = severity,
        region_ids = {},
        population_loss = 0,
        extinctions = {}
    }
    climate.event_sequence = event.id

    local population_before = 0
    for index = 1, #biosphere.species do
        population_before = population_before + species_total(biosphere.species[index])
    end
    for selected_index = 1, #selected do
        local region_index = selected[selected_index]
        local region = map.regions[region_index]
        event.region_ids[#event.region_ids + 1] = region.id
        region.disturbance = math.max(region.disturbance or 0, severity)
        region.disaster_type = kind
        region.fertility = clamp((region.fertility or 0.5) - severity * profile.fertility, 0.04, 1)
        region.biomass = clamp((region.biomass or 0) * (1 - severity * profile.fertility), 0, 1)

        for species_index = 1, #biosphere.species do
            local species = biosphere.species[species_index]
            local population = species.populations[region_index] or 0
            if population > 0 then
                local susceptibility = disaster_susceptibility(kind, species, region, profile)
                local loss_fraction = clamp(severity * susceptibility, 0, 0.96)
                species.populations[region_index] = math.max(0, population * (1 - loss_fraction))
            end
        end
    end

    if kind == "volcanic_winter" then
        climate.cooling_years = math.max(climate.cooling_years or 0, 3)
        climate.cooling_strength = math.max(climate.cooling_strength or 0, 0.075 * severity)
    end

    Biosphere.recalculate(map, biosphere)
    for index = 1, #biosphere.species do
        local species = biosphere.species[index]
        if not before[species.id] and species.extinct then
            event.extinctions[#event.extinctions + 1] = species.id
        end
    end
    event.population_loss = math.max(0, population_before - biosphere.total_population)
    append_limited(climate.disaster_log, event, 80)
    if #event.extinctions >= 2 then
        Biosphere.begin_recovery(world, kind, severity, #event.extinctions)
    end
    return event
end

function Disasters.roll(world, rng)
    local climate = Climate.initialize(world)
    if not climate or not rng then return nil end
    local stress = math.abs(climate.global_temperature_anomaly or 0) +
        math.abs(climate.global_moisture_anomaly or 0)
    local chance = 0.025 + clamp(stress * 0.12, 0, 0.035)

    if rng:chance(0.0035) then
        local all_regions = {}
        for index = 1, #world.planet.map.regions do all_regions[#all_regions + 1] = index end
        return Disasters.trigger(world, "volcanic_winter", all_regions, 0.28 + rng:float() * 0.22)
    end

    if not rng:chance(chance) then return nil end
    local region_index = rng:int(1, #world.planet.map.regions)
    local region = world.planet.map.regions[region_index]
    local kind
    if (region.temperature or 0) > 0.76 and (region.moisture or 0) < 0.42 then
        kind = "wildfire"
    elseif (region.moisture or 0) < 0.18 then
        kind = "drought"
    elseif (region.temperature or 0) > 0.78 then
        kind = "heatwave"
    elseif (region.temperature or 0) < 0.18 then
        kind = "cold_snap"
    elseif (region.moisture or 0) > 0.86 then
        kind = "flood"
    else
        kind = "storm"
    end
    return Disasters.trigger(world, kind, { region_index }, 0.12 + rng:float() * 0.18)
end

EON.Disasters = Disasters
EON.TidalSurvey = TidalSurvey

function Biosphere.migrate(map, biosphere, scale, accumulate, observer, cohort)
    local moved_total = 0
    scale = clamp(tonumber(scale) or 1, 0, 1)
    if not accumulate then biosphere.last_migration_events = {} end
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        local deltas = {}
        species.migration_in = species.migration_in or {}
        species.migration_out = species.migration_out or {}
        for region_index = 1, #map.regions do
            deltas[region_index] = 0
            if not accumulate then
                species.migration_in[region_index] = 0
                species.migration_out[region_index] = 0
            else
                species.migration_in[region_index] = species.migration_in[region_index] or 0
                species.migration_out[region_index] = species.migration_out[region_index] or 0
            end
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
                        local amount = math.min(population * 0.035 * mobility * scale, free * 0.10)
                        if amount > 0 then
                            if cohort then Cohort.edge(cohort,species,region_index,best_index,amount) end
                            deltas[region_index] = deltas[region_index] - amount
                            deltas[best_index] = deltas[best_index] + amount
                            species.migration_out[region_index] = species.migration_out[region_index] + amount
                            species.migration_in[best_index] = species.migration_in[best_index] + amount
                            if #biosphere.last_migration_events < 256 then
                                biosphere.migration_event_sequence = (tonumber(biosphere.migration_event_sequence) or 0) + 1
                                biosphere.last_migration_events[#biosphere.last_migration_events + 1] = {
                                    id = biosphere.migration_event_sequence,
                                    species_id = species.id,
                                    from_region = region_index,
                                    to_region = best_index,
                                    amount = amount,
                                    season_index = biosphere.current_season_index or 1
                                }
                            end
                            if observer and (observer.land[region_index] or observer.land[best_index])
                                and (not observer.movement or amount>observer.movement.amount) then
                                observer.movement={species_id=species.id,from=region_index,to=best_index,
                                    season=biosphere.current_season_index,amount=amount,
                                    before={source=population,target=species.populations[best_index] or 0}}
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
        local m=observer and observer.movement
        if m and m.species_id==species.id and not m.after then
            m.after={source=species.populations[m.from],target=species.populations[m.to]}
        end
    end
    biosphere.migration_total = accumulate and ((biosphere.migration_total or 0) + moved_total) or moved_total
    return moved_total
end

local function update_producers(map, biosphere, scale, recovery_intensity, insolation)
    scale = tonumber(scale) or 1
    recovery_intensity = clamp(tonumber(recovery_intensity) or 0, 0, 1)
    local light = insolation or 1
    local light_deficit = math.max(0, 0.58 - light)
    local snapshot = {}
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        snapshot[species.id] = {}
        for region_index = 1, #map.regions do
            snapshot[species.id][region_index] = species.populations[region_index] or 0
        end
    end
    local competitors = active_species_by_region(biosphere.species, #map.regions, snapshot)
    for region_index = 1, #map.regions do map.regions[region_index].competition_pressure = 0 end
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        if species.role == "producer" and not species.extinct then
            for region_index = 1, #map.regions do
                local region = map.regions[region_index]
                local population = species.populations[region_index] or 0
                local fit = fitness(species, region)
                local capacity = capacity_for(species, region)
                local pressure = competition_pressure_for(species, region_index, competitors[region_index], snapshot, capacity)
                local competition_factor = 1 / (1 + pressure * 0.72)
                region.competition_pressure = math.max(region.competition_pressure or 0, pressure)
                local recovery_boost = 1 + recovery_intensity * (1 - (region.biomass or 0)) * 0.72
                local growth = population * species.base_growth * fit * (1 - population / capacity) *
                    scale * competition_factor * recovery_boost * light
                local light_loss = population * light_deficit * 0.66 * scale
                species.populations[region_index] = clamp(population + growth - light_loss, 0, capacity)
                species.competition_index = (species.competition_index or 0) * 0.75 + pressure * 0.25
            end
        end
    end
end

local function apply_predation(map, biosphere, by_id, scale, shaorn_watch, world)
    scale = tonumber(scale) or 1
    local losses = {}
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        losses[species.id] = {}
        for region_index = 1, #map.regions do losses[species.id][region_index] = 0 end
    end

    for predator_index = 1, #biosphere.species do
        local predator = biosphere.species[predator_index]
        if predator.role ~= "producer" and not predator.extinct and #predator.diet > 0 then
            for region_index = 1, #map.regions do
                local predator_count = predator.populations[region_index] or 0
                if predator_count > 0.05 then
                    local available, raw_available = 0, 0
                    for diet_index = 1, #predator.diet do
                        local prey = by_id[predator.diet[diet_index]]
                        if prey then
                            local n = math.max(0, prey.populations[region_index] or 0)
                            raw_available = raw_available + n
                            available = available + n * Ecology.capture(predator, prey)
                        end
                    end
                    if available > 0 then
                        local budget = predator_count * (0.025 + (predator.traits.efficiency or 0.5) * 0.055) * scale
                        local consumed = math.min(raw_available, budget * available / math.max(0.000001, raw_available))
                        for diet_index = 1, #predator.diet do
                            local prey = by_id[predator.diet[diet_index]]
                            if prey then
                                local stock=math.max(0,prey.populations[region_index] or 0)
                                local prey_count = stock * Ecology.capture(predator, prey)
                                local share=consumed * prey_count / available
                                losses[prey.id][region_index] = losses[prey.id][region_index] + share
                                if shaorn_watch and shaorn_watch.sites[region_index] then
                                    ShaornWatch.feed(shaorn_watch,predator,region_index,predator_count,prey,stock,share)
                                end
                            end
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
    if shaorn_watch then ShaornWatch.finish(world,shaorn_watch,losses,by_id) end
end

local function update_consumers(map, biosphere, by_id, scale, tidal_protection, cohort)
    scale = tonumber(scale) or 1
    local snapshot = {}
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        snapshot[species.id] = {}
        for region_index = 1, #map.regions do snapshot[species.id][region_index] = species.populations[region_index] or 0 end
    end

    local competitors = active_species_by_region(biosphere.species, #map.regions, snapshot)
    for region_index = 1, #map.regions do
        map.regions[region_index].competition_pressure = map.regions[region_index].competition_pressure or 0
    end
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        local fitness_sum = 0
        local competition_sum, occupied_regions = 0, 0
        if species.role ~= "producer" and not species.extinct then
            for region_index = 1, #map.regions do
                local region = map.regions[region_index]
                local population = snapshot[species.id][region_index]
                local fit = fitness(species, region)
                fitness_sum = fitness_sum + fit
                if population > 0.0001 then
                    local food = 0
                    for diet_index = 1, #species.diet do
                        local prey_id = species.diet[diet_index]
                        if by_id[prey_id] then food = food + (snapshot[prey_id][region_index] or 0) * Ecology.capture(species, by_id[prey_id]) end
                    end
                    local food_factor = clamp(food / (population * 2.0 + 0.5), 0, 1)
                    local capacity = capacity_for(species, region)
                    local pressure = competition_pressure_for(species, region_index, competitors[region_index], snapshot, capacity)
                    local competition_factor = 1 / (1 + pressure * 0.85)
                    region.competition_pressure = math.max(region.competition_pressure or 0, pressure)
                    competition_sum = competition_sum + pressure
                    occupied_regions = occupied_regions + 1
                    local births = population * species.base_growth * fit * food_factor * competition_factor * scale
                    local habitat_loss=(1-fit)*.045
                    if tidal_protection and species.id==tidal_protection.species_id
                        and species.lineage_id==tidal_protection.lineage_id and region_index==tidal_protection.region_id then
                        local relief=Tidal.relief(tidal_protection,species,region,fit,population,scale)
                        habitat_loss=habitat_loss-relief
                    end
                    local deaths = population * (species.base_mortality + (1 - food_factor) * 0.12 + habitat_loss + pressure * 0.008) * scale
                    species.populations[region_index] = clamp(population + births - deaths, 0, capacity)
                    if cohort and cohort.sp==species then
                        Cohort.birth(cohort,species,region_index,population,births,deaths,capacity,species.populations[region_index],region)
                    end
                end
            end
        else
            for region_index = 1, #map.regions do fitness_sum = fitness_sum + fitness(species, map.regions[region_index]) end
        end
        species.mean_fitness = fitness_sum / #map.regions
        if species.role ~= "producer" then
            species.competition_index = occupied_regions > 0 and competition_sum / occupied_regions or 0
        end
    end
end

local function mutate(species, rng, year)
    local names = { "efficiency", "resilience", "mobility", "thermal_optimum", "moisture_optimum", "tolerance", "attack", "defense", "immunity", "communication", "memory", "learning", "sociality", "manipulation", "senses" }
    local trait = names[rng:int(1, #names)]
    local old_value = species.traits[trait] or 0.5
    local minimum = (trait == "thermal_optimum" or trait == "moisture_optimum") and 0 or 0.05
    local new_value = clamp(old_value + (rng:float() - 0.5) * 0.10, minimum, 1)
    local parent_lineage_id = species.lineage_id or species.id
    species.traits[trait] = new_value
    species.generation = (species.generation or 0) + 1
    species.mutation_count = (species.mutation_count or 0) + 1
    species.lineage_id = parent_lineage_id .. "/" .. tostring(species.generation)
    return {
        kind = "mutation",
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



local function adapt_to_climate(map, biosphere, year)
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        if not species.extinct and (species.total_population or 0) >= 1 then
            local temperature_sum, moisture_sum, weight_sum = 0, 0, 0
            for region_index = 1, #map.regions do
                local population = species.populations[region_index] or 0
                if population > 0.05 then
                    local region = map.regions[region_index]
                    temperature_sum = temperature_sum + (region.climate_mean_temperature or region.temperature or 0.5) * population
                    moisture_sum = moisture_sum + (region.climate_mean_moisture or region.moisture or 0.5) * population
                    weight_sum = weight_sum + population
                end
            end
            if weight_sum > 0 then
                local resilience = clamp(species.traits.resilience or 0.5, 0, 1)
                local rate = 0.0028 + resilience * 0.0018
                local targets = {
                    { trait = "thermal_optimum", value = temperature_sum / weight_sum },
                    { trait = "moisture_optimum", value = moisture_sum / weight_sum }
                }
                for target_index = 1, #targets do
                    local trait = targets[target_index].trait
                    local target = targets[target_index].value
                    local old_value = tonumber(species.traits[trait]) or 0.5
                    local delta = clamp(target - old_value, -rate, rate)
                    if math.abs(delta) >= 0.00025 then
                        local new_value = clamp(old_value + delta, 0, 1)
                        species.traits[trait] = new_value
                        species.adaptation_count = (species.adaptation_count or 0) + 1
                        push_bounded(biosphere.mutation_log, {
                            kind = "adaptation",
                            year = year,
                            species_id = species.id,
                            trait = trait,
                            from = old_value,
                            to = new_value,
                            generation = species.generation or 0,
                            parent_lineage_id = species.lineage_id or species.id,
                            lineage_id = species.lineage_id or species.id
                        }, 512)
                    end
                end
            end
        end
    end
end

function Biosphere.adapt_to_climate(world, year)
    if not world or not world.planet or not world.planet.map or not world.planet.biosphere then return false end
    Biosphere.recalculate(world.planet.map, world.planet.biosphere)
    adapt_to_climate(world.planet.map, world.planet.biosphere,
        tonumber(year) or ((world.meta and world.meta.year or 0) + 1))
    return true
end

function Biosphere.competition_pressure(map, biosphere, species_id, region_index)
    if not map or not biosphere then return 0 end
    local species
    for index = 1, #biosphere.species do
        if biosphere.species[index].id == species_id then species = biosphere.species[index]; break end
    end
    if not species or not map.regions[region_index] then return 0 end
    return competition_pressure_for(species, region_index, biosphere.species, nil, map.regions[region_index].capacity)
end

local function speciate(world, species_id, region_indices, reason, cohort)
    if not world or not world.planet or not world.planet.map or not world.planet.biosphere then
        return nil, "world_has_no_biosphere"
    end
    local map, biosphere = world.planet.map, world.planet.biosphere
    biosphere.speciation_log = biosphere.speciation_log or {}
    if #biosphere.species >= 32 then return nil, "species_limit_reached" end

    local parent
    for index = 1, #biosphere.species do
        if biosphere.species[index].id == species_id then parent = biosphere.species[index]; break end
    end
    if not parent or parent.extinct then return nil, "parent_species_unavailable" end
    if (parent.total_population or 0) < 4 then return nil, "parent_population_too_small" end

    local selected, selected_lookup = {}, {}
    if type(region_indices) == "number" then region_indices = { region_indices } end
    if type(region_indices) == "table" then
        for index = 1, #region_indices do
            local region_index = math.floor(tonumber(region_indices[index]) or 0)
            if map.regions[region_index] and not selected_lookup[region_index] and
                (parent.populations[region_index] or 0) >= 0.5 then
                selected_lookup[region_index] = true
                selected[#selected + 1] = region_index
            end
        end
    else
        local best_index, best_divergence = nil, 0
        for index = 1, #map.regions do
            local region = map.regions[index]
            local population = parent.populations[index] or 0
            if population >= 1 then
                local temperature_gap = math.abs((region.climate_mean_temperature or region.temperature or 0.5) -
                    (parent.traits.thermal_optimum or 0.5))
                local moisture_gap = math.abs((region.climate_mean_moisture or region.moisture or 0.5) -
                    (parent.traits.moisture_optimum or 0.5))
                local divergence = temperature_gap * 0.65 + moisture_gap * 0.55
                if divergence > best_divergence then best_divergence, best_index = divergence, index end
            end
        end
        if not best_index or best_divergence < 0.12 then return nil, "no_isolated_climate_niche" end
        selected[1] = best_index
        selected_lookup[best_index] = true
        local target = map.regions[best_index]
        for neighbor_index = 1, #(target.neighbors or {}) do
            local candidate_index = target.neighbors[neighbor_index]
            local candidate = map.regions[candidate_index]
            if candidate and (parent.populations[candidate_index] or 0) >= 0.5 then
                local temperature_gap = math.abs((candidate.climate_mean_temperature or candidate.temperature or 0.5) -
                    (target.climate_mean_temperature or target.temperature or 0.5))
                local moisture_gap = math.abs((candidate.climate_mean_moisture or candidate.moisture or 0.5) -
                    (target.climate_mean_moisture or target.moisture or 0.5))
                if temperature_gap + moisture_gap <= 0.24 and not selected_lookup[candidate_index] then
                    selected_lookup[candidate_index] = true
                    selected[#selected + 1] = candidate_index
                end
            end
        end
    end
    if #selected == 0 then return nil, "no_viable_isolated_population" end

    local target_temperature, target_moisture, total_weight = 0, 0, 0
    for index = 1, #selected do
        local region_index = selected[index]
        local region = map.regions[region_index]
        local population = parent.populations[region_index] or 0
        target_temperature = target_temperature + (region.climate_mean_temperature or region.temperature or 0.5) * population
        target_moisture = target_moisture + (region.climate_mean_moisture or region.moisture or 0.5) * population
        total_weight = total_weight + population
    end
    if total_weight < 1 then return nil, "isolated_population_too_small" end
    target_temperature, target_moisture = target_temperature / total_weight, target_moisture / total_weight

    local sequence = math.max(#biosphere.species, tonumber(biosphere.species_sequence) or 0) + 1
    local child = clone(parent)
    child.id = parent.id .. "_s" .. tostring(sequence)
    child.name = (parent.name or parent.id) .. " · экотип " .. tostring(sequence)
    child.traits = clone(parent.traits)
    local thermal_shift = clamp((target_temperature - (parent.traits.thermal_optimum or 0.5)) * 0.42, -0.18, 0.18)
    local moisture_shift = clamp((target_moisture - (parent.traits.moisture_optimum or 0.5)) * 0.42, -0.18, 0.18)
    if math.abs(thermal_shift) < 0.035 and math.abs(moisture_shift) < 0.035 then
        if math.abs(target_temperature - (parent.traits.thermal_optimum or 0.5)) >=
            math.abs(target_moisture - (parent.traits.moisture_optimum or 0.5)) then
            thermal_shift = (target_temperature >= (parent.traits.thermal_optimum or 0.5)) and 0.035 or -0.035
        else
            moisture_shift = (target_moisture >= (parent.traits.moisture_optimum or 0.5)) and 0.035 or -0.035
        end
    end
    child.traits.thermal_optimum = clamp((child.traits.thermal_optimum or 0.5) + thermal_shift, 0, 1)
    child.traits.moisture_optimum = clamp((child.traits.moisture_optimum or 0.5) + moisture_shift, 0, 1)
    child.traits.tolerance = clamp((child.traits.tolerance or 0.5) * 0.94, 0.18, 1)
    child.populations, child.migration_in, child.migration_out = {}, {}, {}
    child.total_population = 0
    for index = 1, #map.regions do
        child.populations[index] = 0
        child.migration_in[index] = 0
        child.migration_out[index] = 0
    end

    local transferred = 0
    local source_anchor
    for index = 1, #selected do
        local region_index = selected[index]
        local population = parent.populations[region_index] or 0
        if index==1 and Cohort.wants_origin(cohort,parent.id) then source_anchor=population end
        local amount = population * 0.32
        parent.populations[region_index] = math.max(0, population - amount)
        child.populations[region_index] = amount
        transferred = transferred + amount
    end
    if transferred < 0.5 then
        for index = 1, #selected do
            local region_index = selected[index]
            local amount = child.populations[region_index] or 0
            parent.populations[region_index] = (parent.populations[region_index] or 0) + amount
            child.populations[region_index] = 0
        end
        return nil, "isolated_population_too_small"
    end

    child.parent_species_id = parent.id
    child.parent_lineage_id = parent.lineage_id or parent.id
    child.lineage_id = child.parent_lineage_id .. "/S" .. tostring(sequence)
    child.founder_traits = clone(child.traits)
    child.origin_year = tonumber(world.meta.year) or tonumber(biosphere.year) or 0
    child.generation = (parent.generation or 0) + 1
    child.mutation_count = 0
    child.adaptation_count = 0
    child.speciation_count = 0
    child.speciation_cooldown = 12
    child.competition_index = 0
    child.extinct = false
    child.mean_fitness = 0
    child.diet = clone(parent.diet or {})
    child.habitats = clone(parent.habitats or {})
    parent.speciation_count = (parent.speciation_count or 0) + 1
    parent.speciation_cooldown = 12
    biosphere.species_sequence = sequence
    Ecology.init_species(child, #map.regions, true)
    biosphere.species[#biosphere.species + 1] = child
    local event = {
        id = sequence,
        year = tonumber(world.meta.year) or tonumber(biosphere.year) or 0,
        parent_species_id = parent.id,
        child_species_id = child.id,
        parent_lineage_id = child.parent_lineage_id,
        child_lineage_id = child.lineage_id,
        region_ids = {},
        transferred_population = transferred,
        thermal_optimum = child.traits.thermal_optimum,
        moisture_optimum = child.traits.moisture_optimum,
        reason = tostring(reason or "климатическая изоляция")
    }
    for index = 1, #selected do event.region_ids[#event.region_ids + 1] = map.regions[selected[index]].id end
    push_bounded(biosphere.speciation_log, event, 128)
    if source_anchor then Cohort.origin(cohort,parent,child,event,source_anchor) end
    Biosphere.recalculate(map, biosphere)
    world.planet.ecology = world.planet.ecology or {}
    world.planet.ecology.biomass = biosphere.biomass_index
    world.planet.ecology.biodiversity = biosphere.living_species / math.max(1, #biosphere.species)
    return child, event
end

function Biosphere.speciate(world,species_id,region_indices,reason)
    return speciate(world,species_id,region_indices,reason)
end

local function try_speciation(world, rng, year, cohort)
    local biosphere = world.planet.biosphere
    if #biosphere.species >= 32 then return end
    local initial_count = #biosphere.species
    for index = 1, initial_count do
        local species = biosphere.species[index]
        species.speciation_cooldown = math.max(0, (species.speciation_cooldown or 0) - 1)
        if not species.extinct and (species.total_population or 0) >= 24 and
            (species.speciation_count or 0) < 2 and (species.speciation_cooldown or 0) == 0 and
            ((species.adaptation_count or 0) + (species.mutation_count or 0)) >= 5 then
            local founder = species.founder_traits or species.traits
            local divergence = math.abs((species.traits.thermal_optimum or 0.5) -
                (founder.thermal_optimum or 0.5)) +
                math.abs((species.traits.moisture_optimum or 0.5) - (founder.moisture_optimum or 0.5))
            local speciation_chance = divergence >= 0.30 and 1 or clamp(0.025 + divergence * 0.35, 0.025, 0.12)
            if divergence >= 0.075 and rng:chance(speciation_chance) then
                speciate(world,species.id,nil,"адаптация к климатической нише",cohort)
                if #biosphere.species >= 32 then return end
            end
        end
    end
end

local function update_recovery(world, year)
    local biosphere = world.planet.biosphere
    local state = ensure_recovery_state(biosphere)
    local extinction_count = #(biosphere.extinction_log or {})
    local new_extinctions = extinction_count - (state.last_extinction_count or 0)
    if new_extinctions >= 2 and not state.active then
        Biosphere.begin_recovery(world, "массовое вымирание", 0.58, new_extinctions)
        state = ensure_recovery_state(biosphere)
    end
    state.last_extinction_count = extinction_count
    if state.active then
        state.recovery_years = state.recovery_years + 1
        local biomass_progress = clamp((biosphere.biomass_index or 0) / 0.52, 0, 1)
        local baseline = math.max(1, tonumber(biosphere.initial_species_count) or 8)
        local biodiversity_progress = clamp((biosphere.living_species or 0) / baseline, 0, 1)
        state.progress = clamp(biomass_progress * 0.62 + biodiversity_progress * 0.38, 0, 1)
        state.intensity = math.max(0, state.intensity - 0.012)
        if state.recovery_years >= 3 and state.progress >= 0.82 and state.intensity <= 0.22 then
            state.active = false
            state.recovered_year = year
            push_bounded(state.events, {
                year = year,
                cause = "восстановление экосистемы",
                severity = 0,
                extinct_species = 0,
                living_species = biosphere.living_species or 0,
                progress = state.progress
            }, 32)
        end
    end
    world.planet.ecology = world.planet.ecology or {}
    world.planet.ecology.recovery = state.progress
    world.planet.ecology.recovery_active = state.active
end

function Biosphere.season_step(world, rng)
    assert(world and world.planet and world.planet.map and world.planet.biosphere, "world has no biosphere")
    local climate = Climate.initialize(world)
    local map = world.planet.map
    local biosphere = world.planet.biosphere
    local season_index = climate.season_index or 1
    local year = (world.meta.year or 0) + 1
    rng = rng or RNG.new((world.meta.seed or 1) + year * 4 + season_index)

    local run=Situations.session(world)
    if run and run.mode=="active" and not run.start then Situations.changes.begin(world,run,year) end
    if season_index == 1 then Climate.begin_year(world, year) end
    Climate.apply_season(world, season_index)
    local origin=world.planet.kalduzh_origin
    local work=type(origin)=="table" and origin.supply_work
    if type(work)=="table" and work.perishable then
        KalduzhReserve.begin(world,season_index)
    end
    DarkMats.season(world)
    biosphere.current_season_index = season_index
    local shaorn_applied=world.planet.shaorn_origin and ShaornWater.season(world,season_index)

    local by_id = species_by_id(biosphere)
    local cohort=run and run.mode=="active" and run.explicit_only==true and Cohort.begin(world,by_id)
    local recovery = ensure_recovery_state(biosphere)
    update_producers(map, biosphere, 0.25, recovery.active and recovery.intensity or 0, climate.insolation)
    local shaorn_watch=shaorn_applied and ShaornWatch.begin(world,season_index)
    if cohort then Cohort.check(cohort,"stock") end
    apply_predation(map, biosphere, by_id, 0.25, shaorn_watch, world)
    if cohort then Cohort.debit(cohort,"predation") end
    update_consumers(map,biosphere,by_id,0.25,Tidal.season(world),cohort)
    if cohort then Cohort.check(cohort,"birth_budget") end
    local migration_scale = 0.25 * (1 + (recovery.active and recovery.intensity or 0) * 0.35)
    Ecology.season(world, 0.25)
    if cohort then Cohort.debit(cohort,"ecology") end
    Biosphere.migrate(map,biosphere,migration_scale,season_index~=1,run and run.start and run,cohort)
    if cohort then Cohort.after_migrate(cohort) end
    if shaorn_applied then
        ShaornCrossing.age(world,season_index)
        ShaornCrossing.season(world,season_index,capacity_for)
    end
    -- Reserve work draws from real local stock after regular feeding and
    -- seasonal ecology. A preflight projection or old save cannot opt in.
    if type(work)=="table" then
        KalduzhSupply.season(world,season_index)
        KalduzhSupply.practice_season(world,season_index)
        if origin.community_id then Civilization.k2_season(world,season_index) end
        if work.tidal_survey_enabled and work.tidal_survey then TidalSurvey.season(world,season_index) end
    end

    climate.season_index = (season_index % 4) + 1
    if climate.season_index ~= 1 then
        if cohort then Cohort.check(cohort,"stock");Cohort.finish(cohort) end
        return world, false
    end

    biosphere.year = year
    world.meta.year = year
    if world.calendar then world.calendar.year = year end
    Biosphere.recalculate(map, biosphere)
    adapt_to_climate(map, biosphere, year)

    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        if not species.extinct and species.total_population > 0.5 and rng:chance(species.mutation_rate or 0.001) then
            push_bounded(biosphere.mutation_log, mutate(species, rng, year), 512)
        end
    end

    Ecology.coevolve(world, year)
    if cohort then Cohort.check(cohort,"annual_cull") end
    try_speciation(world,rng,year,cohort)
    if cohort then Cohort.check(cohort,"annual_split") end
    local native_disaster=Disasters.roll(world, rng)
    Biosphere.recalculate(map, biosphere)
    if cohort then Cohort.check(cohort,"annual_weather") end
    Ecology.refresh_diets(world, year)
    local need_samples,record_intake=SettlementNeeds.sample(world,year)
    Civilization.step(world, year, run and run.expansion_site,record_intake)
    if cohort then Cohort.check(cohort,"annual_society") end
    if run and run.start then Situations.changes.development(world,run) end
    Politics.step(world, year, run and Situations)
    Technology.step(world, year)
    Science.step(world, year)
    Projects.finish_year(world,year)
    Passages.finish(world,year)
    Creator.step(world, year)
    biosphere.civilization_population = world.civilization.population
    Biosphere.recalculate(map, biosphere)
    update_recovery(world, year)
    if Chronicle.step(world, year, Civilization) then
        Politics.initialize(world)
        Technology.initialize(world)
        Science.initialize(world)
        Creator.initialize(world)
        biosphere.civilization_population = world.civilization.population
        Biosphere.recalculate(map, biosphere)
    end
    if run and run.start then Situations.changes.finish(world,run) end
    Planetary.step(world,year)
    Figures.step(world,year)
    FiguresWork.step(world,year)
    if need_samples then SettlementNeeds.finish(world,year,need_samples) end
    Chronicle.collect(world,native_disaster)
    biosphere.climate_snapshot = {
        temperature = climate.global_temperature_anomaly or 0,
        moisture = climate.global_moisture_anomaly or 0,
        disaster_count = #climate.disaster_log
    }
    record_statistics(map, biosphere)
    if cohort then Cohort.check(cohort,"annual_late");Cohort.finish(cohort) end
    world.planet.ecology = world.planet.ecology or {}
    world.planet.ecology.biomass = biosphere.biomass_index
    world.planet.ecology.biodiversity = biosphere.living_species / math.max(1, #biosphere.species)
    return world, true
end

function Biosphere.step(world, rng)
    assert(world and world.planet and world.planet.map and world.planet.biosphere, "world has no biosphere")
    rng = rng or RNG.new((world.meta.seed or 1) + (world.meta.year or 0) + 1)
    for season_index = 1, 4 do
        Biosphere.season_step(world, rng)
    end
    return world
end

EON.Biosphere = Biosphere

local WorldGen = {}
local CURRENT_GENERATOR = 6
local function orbit_roll(root, version)
    local rng = root:fork(version == 2 and "eon.planet.orbit.v1" or "eon.planet.orbit.v2")
    if not rng:chance(0.10) then return nil end
    local mean, swing = rng:float(), rng:float()
    local dim = rng:fork("eon.planet.orbit.dim"):chance(0.25)
    local period, phase = rng:int(180, 460), 2 * math.pi * rng:float()
    return {mean=mean, swing=swing, dim=dim, period=period, phase=phase}
end

local function world_profile(root, version, orbit)
    if version < 3 then return nil end
    local profile = generate_planet_profile(root:fork("eon.planet.profile.v1"))
    -- In v3/v4 the dim orbit inherited a narrow swing but ordinary light.
    -- Only new dim worlds express the lower long-term irradiation in the profile.
    if version >= 5 and orbit and orbit.dim then
        profile.insolation = profile.insolation * (0.63 + 0.04 * orbit.mean)
    end
    return profile
end

function WorldGen.map_for_seed(seed, requested_generator_version)
    seed = tonumber(seed) or 1
    local version = tonumber(requested_generator_version) or CURRENT_GENERATOR
    if version == 2 then
        return map_generate(RNG.new(seed):fork("eon.planet.map.v2")), nil
    end
    local root = RNG.new(seed)
    local profile = world_profile(root, math.max(3, version), orbit_roll(root, version))
    return map_generate(root:fork("eon.planet.map.v3"), profile), profile
end

local function initial_climate(orbit, version, profile)
    local climate = {}
    if orbit then
        local mean, swing, dim = orbit.mean, orbit.swing, orbit.dim
        if version == 2 then
            climate.orbit = {
                mean = dim and (0.45 + 0.025 * mean) or (0.32 + 0.44 * mean),
                amplitude = dim and (0.005 + 0.020 * swing) or (0.10 + 0.40 * swing),
                period = orbit.period,
                phase = orbit.phase
            }
        else
            climate.orbit = {
                mean = clamp(profile.insolation * (0.92 + mean * 0.08), 0.04, 0.99),
                amplitude = dim and (0.005 + 0.020 * swing) or (0.08 + 0.28 * swing),
                period = orbit.period,
                phase = orbit.phase
            }
        end
        climate.insolation = orbit_light(climate.orbit, 0)
    elseif profile then
        climate.insolation = profile.insolation
    end
    return climate
end

local function seed_founder_traits(biosphere, root, generator_version, map)
    local coastal_pattern=0
    -- The coastline is a starting condition only; old worlds keep their trajectory.
    if generator_version>=6 then
        local ocean,coasts=0,0
        for _,r in ipairs(map.regions) do
            if r.biome=="ocean" then
                ocean=ocean+1
                for _,index in ipairs(r.neighbors) do
                    if map.regions[index].biome~="ocean" then coasts=coasts+1; break end
                end
            end
        end
        coastal_pattern=clamp((coasts/math.max(1,ocean)-.61)/.18,0,1)
            *clamp((ocean/#map.regions-.18)/.12,0,1)
    end
    local role_genes = {
        producer = { attack = 0.27, defense = 0.54, immunity = 0.60 },
        herbivore = { attack = 0.39, defense = 0.57, immunity = 0.53 },
        omnivore = { attack = 0.48, defense = 0.54, immunity = 0.56 },
        predator = { attack = 0.60, defense = 0.50, immunity = 0.54 }
    }
    -- A separate stream preserves the existing map, populations and cognition rolls.
    if generator_version >= 4 then
        local phenotype_rng = root:fork("eon.biosphere.phenotype.v1")
        for _, species in ipairs(biosphere.species) do
            local base = role_genes[species.role] or role_genes.herbivore
            local rng = phenotype_rng:fork(species.id)
            local mobility = species.traits.mobility or 0.5
            local resilience = species.traits.resilience or 0.5
            species.traits.attack = clamp(base.attack + (mobility - 0.5) * 0.10 +
                (rng:float() - 0.5) * 0.16, 0.05, 0.95)
            species.traits.defense = clamp(base.defense + (resilience - 0.5) * 0.10 +
                (rng:float() - 0.5) * 0.16, 0.05, 0.95)
            species.traits.immunity = clamp(base.immunity + (resilience - 0.5) * 0.08 +
                (rng:float() - 0.5) * 0.12, 0.05, 0.95)
        end
    end

    -- Cognitive potential is species-specific and seeded independently from map and population streams.
    local cognition_rng = root:fork("eon.biosphere.cognition.v1")
    local cognition_traits = { "communication", "memory", "learning", "sociality", "manipulation", "senses" }
    for _, species in ipairs(biosphere.species) do
        for _, trait in ipairs(cognition_traits) do
            local base = species.traits[trait] or 0.25
            species.traits[trait] = clamp(base + (cognition_rng:float() - 0.5) * 0.28, 0.02, 0.98)
        end
        local h,t=species.habitats,species.traits
        if coastal_pattern>0 and species.role~="producer" and (h.ocean or 0)>=.60
            and (h.wetland or 0)>=.55 then
            -- A broken shoreline favours tool use and shared cues, at
            -- the expense of long-distance sensing and group cohesion.
            t.manipulation=clamp(t.manipulation+.23*coastal_pattern,.02,.98)
            t.learning=clamp(t.learning+.15*coastal_pattern,.02,.98)
            t.communication=clamp(t.communication+.13*coastal_pattern,.02,.98)
            t.senses=clamp(t.senses-.16*coastal_pattern,.02,.98)
            t.sociality=clamp(t.sociality-.11*coastal_pattern,.02,.98)
        end
        species.founder_traits = clone(species.traits)
    end
end

function WorldGen.generate(seed, requested_generator_version)
    seed = tonumber(seed) or 1
    local requested = tonumber(requested_generator_version)
    local generator_version = (requested == 2 or requested == 3 or requested == 4 or requested == 5) and requested or CURRENT_GENERATOR
    local root = RNG.new(seed)
    local orbit = orbit_roll(root, generator_version)
    local profile = world_profile(root, generator_version, orbit)
    local map_rng = root:fork(generator_version == 2 and "eon.planet.map.v2" or "eon.planet.map.v3")
    local biosphere_rng = root:fork(generator_version == 2 and "eon.planet.biosphere.v2" or "eon.planet.biosphere.v3")
    local map = map_generate(map_rng, profile)
    local climate = initial_climate(orbit, generator_version, profile)
    local biosphere = biosphere_generate(map, biosphere_rng, climate.insolation)
    seed_founder_traits(biosphere, root, generator_version, map)

    local world = {
        meta = { version = "0.2.0", schema_version = 2, generator_version = generator_version, seed = seed, year = 0 },
        planet = { map = map, biosphere = biosphere, climate = climate, profile = profile,
            ecology = { biomass = 0, biodiversity = 1, recovery = 0, recovery_active = false } },
        civilization = { population = 0, knowledge = 0, era_name = "Доисторическая эпоха", social = { stability = 0.5 } },
        creator = { influence = 0, intervention_level = "medium" },
        calendar = { year = 0 },
        history = {},
        rng_states = { map = map_rng:get_state(), biosphere = biosphere_rng:get_state() }
    }
    Climate.initialize(world)
    Ecology.initialize(world)
    Civilization.initialize(world)
    Politics.initialize(world)
    Technology.initialize(world)
    Science.initialize(world)
    Creator.initialize(world)
    Chronicle.initialize(world)
    Chronicle.collect(world)
    Planetary.initialize(world)
    biosphere.civilization_population = world.civilization.population
    Biosphere.recalculate(map, biosphere)
    world.planet.ecology.biomass = biosphere.biomass_index
    world.planet.ecology.biodiversity = biosphere.living_species / #biosphere.species
    record_statistics(map, biosphere)
    return world
end

-- Explicit fresh-world initializer for the tidal K2 experiment only.
-- Neither loading nor observing a location creates or moves its population.
function Biosphere.seed_kalduzh_precursor(world)
    local p=world.planet
    local o=p.kalduzh_origin
    local b=p.biosphere
    if world.meta.year~=0 or type(o)~="table" or o.version~=1 or
       o.model~="k2:experimental-timeline-v1" or o.kind~="tidal" then return false,"invalid_precursor_origin" end
    local site=p.map.regions[o.site or 0]
    if not site or site.biome~="ocean" then return false,"invalid_precursor_site" end
    local id="kalduzh_precursor"
    local food=0
    for _,other in ipairs(b.species) do
        if other.id==id then return false,"precursor_exists" end
        if other.id=="cyanobacteria" and not other.extinct then food=other.populations[site.id] or 0 end
    end
    if food<1 then return false,"precursor_food_missing" end
    local traits={
        thermal_optimum=site.climate_mean_temperature,moisture_optimum=site.climate_mean_moisture,
        tolerance=.66,resilience=.68,efficiency=.63,mobility=0,communication=.12,memory=.22,
        learning=.14,sociality=.44,manipulation=.09,senses=.39,attack=.30,defense=.70,immunity=.58
    }
    local sp={id=id,name="Минеральные колонии",lineage_id=id,role="herbivore",trophic_level=2,
        diet={"cyanobacteria"},habitats={ocean=.95},base_growth=.092,base_mortality=.023,mutation_rate=0,
        traits=traits,founder_traits=clone(traits),origin_year=0,generation=0,mutation_count=0,
        adaptation_count=0,speciation_count=0,speciation_cooldown=0,competition_index=0,
        extinct=false,mean_fitness=0,populations={},migration_in={},migration_out={}}
    for i=1,#p.map.regions do
        sp.populations[i]=i==site.id and .8 or 0
        sp.migration_in[i],sp.migration_out[i]=0,0
    end
    Ecology.init_species(sp,#p.map.regions,true)
    b.species[#b.species+1]=sp
    b.species_sequence=math.max(b.species_sequence or 0,#b.species)
    b.initial_species_count=#b.species
    Biosphere.recalculate(p.map,b)
    p.ecology.biomass=b.biomass_index
    p.ecology.biodiversity=b.living_species/#b.species
    record_statistics(p.map,b)
    return true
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

    local generator_version = tonumber(world.meta.generator_version)
    local regenerated_world_state = false
    local regeneration_version = (generator_version == 3 or generator_version == 4 or
        generator_version == 5 or generator_version == CURRENT_GENERATOR) and generator_version or 2
    local seed = tonumber(world.meta.seed) or 1
    local root = RNG.new(seed)
    if regeneration_version >= 3 then
        world.planet.profile = world.planet.profile or
            world_profile(root, regeneration_version, orbit_roll(root, regeneration_version))
    else
        world.planet.profile = nil
    end
    if not world.planet.map or not world.planet.biosphere then
        regenerated_world_state = true
        local map_rng = root:fork(regeneration_version >= 3 and "eon.planet.map.v3" or "eon.planet.map.v2")
        local biosphere_rng = root:fork(regeneration_version >= 3 and
            "eon.planet.biosphere.v3" or "eon.planet.biosphere.v2")
        if not world.planet.map then world.planet.map = map_generate(map_rng, world.planet.profile) end
        if not world.planet.biosphere then
            local initial_light = world.planet.profile and world.planet.profile.insolation
            if regeneration_version >= 4 then
                local orbit = orbit_roll(root, regeneration_version)
                initial_light = initial_climate(orbit, regeneration_version, world.planet.profile).insolation
            end
            world.planet.biosphere = biosphere_generate(world.planet.map, biosphere_rng, initial_light)
            if regeneration_version >= 4 then
                seed_founder_traits(world.planet.biosphere, root, regeneration_version, world.planet.map)
            end
        end
        world.rng_states = world.rng_states or {}
        world.rng_states.map = world.rng_states.map or map_rng:get_state()
        world.rng_states.biosphere = world.rng_states.biosphere or biosphere_rng:get_state()
    end

    world.meta.schema_version = 2
    world.meta.version = world.meta.version or "0.2.0"
    world.meta.generator_version = generator_version or (regenerated_world_state and 2 or 1)
    world.meta.year = tonumber(world.meta.year) or (world.calendar and tonumber(world.calendar.year)) or 0
    world.rng_states = world.rng_states or {}
    world.planet.ecology = world.planet.ecology or {}

    local biosphere = world.planet.biosphere
    biosphere.year = tonumber(world.meta.year) or tonumber(biosphere.year) or 0
    biosphere.statistics_history = biosphere.statistics_history or {}
    biosphere.last_migration_events = biosphere.last_migration_events or {}
    biosphere.migration_event_sequence = tonumber(biosphere.migration_event_sequence) or #biosphere.last_migration_events
    biosphere.mutation_log = biosphere.mutation_log or {}
    biosphere.extinction_log = biosphere.extinction_log or {}
    biosphere.speciation_log = biosphere.speciation_log or {}
    biosphere.species_sequence = math.max(#biosphere.species, tonumber(biosphere.species_sequence) or 0)
    biosphere.initial_species_count = math.max(1, tonumber(biosphere.initial_species_count) or 8)
    biosphere.peak_living_species = math.max(tonumber(biosphere.peak_living_species) or 0, biosphere.living_species or #biosphere.species)
    local recovery_state = ensure_recovery_state(biosphere)
    recovery_state.last_extinction_count = math.max(recovery_state.last_extinction_count, #biosphere.extinction_log)
    for species_index = 1, #biosphere.species do
        local species = biosphere.species[species_index]
        species.generation = tonumber(species.generation) or 0
        species.mutation_count = tonumber(species.mutation_count) or 0
        species.adaptation_count = tonumber(species.adaptation_count) or 0
        species.speciation_count = tonumber(species.speciation_count) or 0
        species.speciation_cooldown = math.max(0, tonumber(species.speciation_cooldown) or 0)
        species.competition_index = tonumber(species.competition_index) or 0
        species.origin_year = tonumber(species.origin_year) or 0
        species.traits = species.traits or {}
        species.traits.moisture_optimum = tonumber(species.traits.moisture_optimum) or 0.5
        species.founder_traits = species.founder_traits or clone(species.traits)
        species.parent_species_id = species.parent_species_id
        species.parent_lineage_id = species.parent_lineage_id
        species.lineage_id = species.lineage_id or species.id
        species.migration_in = species.migration_in or {}
        species.migration_out = species.migration_out or {}
        for region_index = 1, #world.planet.map.regions do
            species.migration_in[region_index] = tonumber(species.migration_in[region_index]) or 0
            species.migration_out[region_index] = tonumber(species.migration_out[region_index]) or 0
        end
    end

    Climate.initialize(world)
    Ecology.initialize(world)
    Civilization.initialize(world)
    Politics.initialize(world)
    Technology.initialize(world)
    Science.initialize(world)
    Creator.initialize(world)
    Chronicle.initialize(world)
    Chronicle.collect(world)
    Planetary.initialize(world)
    biosphere.civilization_population = world.civilization.population
    Biosphere.recalculate(world.planet.map, biosphere)
    if #biosphere.statistics_history == 0 then
        record_statistics(world.planet.map, biosphere)
    end
    world.planet.ecology.biomass = biosphere.biomass_index
    world.planet.ecology.biodiversity = world.planet.biosphere.living_species / math.max(1, #world.planet.biosphere.species)
    world.planet.ecology.recovery = biosphere.recovery_state.progress or 0
    world.planet.ecology.recovery_active = biosphere.recovery_state.active == true
    return world
end

-- Revision 1 preserves the exact running state, including an incomplete year.
-- Legacy files still pass through the Genesis Core schema migration.
local function save_path(slot)
    if sys.get_save_file then return sys.get_save_file("eon", slot) end
    return slot
end

local function save_backup_slot(slot)
    return (slot or DEFAULT_SLOT) .. "_backup"
end

local function has_current_world(world)
    return type(world) == "table" and type(world.meta) == "table"
        and world.meta.schema_version == 2 and type(world.planet) == "table"
        and world.planet.map and world.planet.biosphere and world.planetary
end

-- Revision 2 uses this exact ordered token stream (including separators).
-- Only the traversal / number of modulo operations changes; nothing is memoized.
local function save_key_less(a,b)
    local ta,tb=type(a),type(b)
    if ta~=tb then return ta<tb end
    return a<b
end

local function hash_value(value)
    local hash_value = 1
    local seen = {}
    local function absorb(token)
        token = tostring(token)
        local h, i, n = hash_value, 1, #token
        -- Three Horner steps still fit in the exact integer range of binary64:
        -- (2^31-1)*131^3 + 255*(131^2+131+1) < 2^53.
        while i+2 <= n do
            local a,b,c = token:byte(i,i+2)
            h = (((h*131+a)*131+b)*131+c) % 2147483647
            i = i+3
        end
        -- The separator is itself one byte, so this tail also fits in three steps.
        while i <= n do h=h*131+token:byte(i); i=i+1 end
        hash_value = (h*131+255) % 2147483647
    end
    local function visit(item)
        local kind = type(item)
        absorb(kind)
        if kind == "nil" then
            return
        elseif kind == "boolean" or kind == "string" then
            absorb(item)
        elseif kind == "number" then
            absorb(string.format("%.17g", item))
        elseif kind == "table" then
            if seen[item] then error("cyclic_save_data") end
            seen[item] = true
            -- Do not use # as a density test: sparse and mixed tables are legal.
            -- Check all actual keys before visiting 1..n without allocating / sorting.
            local n, count, dense = #item, 0, true
            for key in pairs(item) do
                if type(key)~="number" or key<1 or key>n or key%1~=0 then
                    dense=false;break
                end
                count=count+1
            end
            if dense and count==n then
                absorb(n)
                for key=1,n do visit(key); visit(item[key]) end
            else
                local keys,strings={},true
                for key in pairs(item) do
                    keys[#keys+1]=key
                    if type(key)~="string" then strings=false end
                end
                if strings then table.sort(keys) else table.sort(keys,save_key_less) end
                absorb(#keys)
                for i=1,#keys do local key=keys[i];visit(key);visit(item[key]) end
            end
            seen[item] = nil
        else
            error("unsupported_save_value_" .. kind)
        end
    end
    visit(value)
    return string.format("%08x", hash_value)
end

local function save_digest(snapshot)
    local value = {}
    for key, item in pairs(snapshot) do value[key] = item end
    value.meta = clone(snapshot.meta)
    value.meta.integrity_checksum = nil
    return hash_value(value)
end

-- Share the existing deterministic save codec with a pending turn quote.
-- A pending field and the loader-only recovery notice are not world changes.
function Save.boundary_stamp(world, omitted_chronicle_key)
    if not has_current_world(world) or type(world.chronicle)~="table" then return nil end
    local projected={}
    for key,value in pairs(world) do projected[key]=value end
    projected.meta=clone(world.meta)
    projected.meta.save_revision=nil
    projected.meta.recovered_from_backup=nil
    projected.chronicle={}
    for key,value in pairs(world.chronicle) do
        if key~=omitted_chronicle_key then projected.chronicle[key]=value end
    end
    return save_digest(projected)
end

-- These four sorts of ordinary civic quotes do not consult the optional
-- evidence ledger. The full save and optimistic replace stamps remain exact.
function Save.civic_quote_stamp(w,omitted)
    local key=Cohort.quote_key(w)
    if not key then return Save.boundary_stamp(w,omitted) end
    local q={}
    for k,v in pairs(w) do q[k]=v end
    q.chronicle={}
    for k,v in pairs(w.chronicle) do if k~=key then q.chronicle[k]=v end end
    return Save.boundary_stamp(q,omitted)
end

local function validate_saved_world(world)
    if not has_current_world(world) then
        return Save.migrate(world)
    end
    local revision = tonumber(world.meta.save_revision) or 1
    if revision > 1 then
        if revision ~= 2 or type(world.meta.integrity_checksum) ~= "string" then
            return nil, "unsupported_save_revision_" .. tostring(revision)
        end
        if save_digest(world) ~= world.meta.integrity_checksum then
            return nil, "save_integrity_failed"
        end
        world.meta.save_revision = nil
        world.meta.integrity_checksum = nil
        return world
    end
    if revision == 1 then
        world.meta.save_revision = nil
        world.meta.generator_version = tonumber(world.meta.generator_version) or 1
        return world
    end
    return nil, "unsupported_save_revision_" .. tostring(revision)
end

local function safe_validate_saved_world(world)
    local ok, migrated, reason = pcall(validate_saved_world, world)
    if not ok then return nil, migrated end
    return migrated, reason
end

local function raw_save_load(slot)
    local path_ok, path = pcall(save_path, slot)
    if not path_ok then return nil, path end
    local ok, world = pcall(sys.load, path)
    if not ok then return nil, world end
    if (not world or not next(world)) and path ~= slot then
        ok, world = pcall(sys.load, slot)
        if not ok then return nil, world end
    end
    if not world or not next(world) then return nil, "save_not_found" end
    return world
end

function Save.save(world, slot)
    if not sys or not sys.save then return false, "defold_sys_save_unavailable" end
    slot = slot or DEFAULT_SLOT
    if not has_current_world(world) then
        local migrated, reason = Save.migrate(clone(world))
        if not migrated then return false, reason end
        world = migrated
    end
    local snapshot = {}
    for key, value in pairs(world) do snapshot[key] = value end
    snapshot.meta = clone(world.meta)
    snapshot.meta.save_revision = 2
    snapshot.meta.integrity_checksum = nil
    snapshot.meta.recovered_from_backup = nil
    snapshot.meta.integrity_checksum = save_digest(snapshot)
    local path_ok, path = pcall(save_path, slot or DEFAULT_SLOT)
    if not path_ok then return false, path end
    local previous = raw_save_load(slot)
    if previous then
        -- A current revision-2 validator reads payload tables and strips loader fields
        -- only on the root metadata. Preserve the original backup while avoiding
        -- a second deep copy of thousands of immutable-to-validation archive rows.
        -- Old schemas may be migrated by the validator and still need full isolation.
        local inspection
        if has_current_world(previous) and tonumber(previous.meta.save_revision)==2 then
            inspection={}
            for key,value in pairs(previous) do inspection[key]=value end
            inspection.meta=clone(previous.meta)
        else inspection=clone(previous) end
        local valid_previous = safe_validate_saved_world(inspection)
        if valid_previous then
            local backup_path_ok, backup_path = pcall(save_path, save_backup_slot(slot))
            if not backup_path_ok then return false, backup_path end
            local backup_ok, backup_result, backup_reason = pcall(sys.save, backup_path, previous)
            if not backup_ok then return false, backup_result end
            if not backup_result then return false, backup_reason or "save_backup_failed" end
        end
    end
    local ok, result, reason = pcall(sys.save, path, snapshot)
    if not ok then return false, result end
    if not result then return false, reason or "save_failed" end
    return true
end

function Save.load(slot)
    if not sys or not sys.load then return nil, "defold_sys_load_unavailable" end
    slot = slot or DEFAULT_SLOT
    local world, primary_reason = raw_save_load(slot)
    if world then
        local loaded, reason = safe_validate_saved_world(world)
        if loaded then return loaded end
        primary_reason = reason
    end
    local backup, backup_reason = raw_save_load(save_backup_slot(slot))
    if backup then
        local recovered, recovery_reason = safe_validate_saved_world(backup)
        if recovered then
            recovered.meta.recovered_from_backup = true
            local repaired = clone(recovered)
            repaired.meta.recovered_from_backup = nil
            Save.save(repaired, slot)
            return recovered
        end
        backup_reason = recovery_reason
    end
    if primary_reason == "save_not_found" and backup_reason == "save_not_found" then
        return nil, "save_not_found"
    end
    return nil, primary_reason or backup_reason or "save_read_failed"
end

-- Strict, non-repairing path for a new world only. sys.load can represent
-- both a missing file and illegible data as {}, so do not use it as an
-- absence probe. Check the fallback locations used by raw_save_load too.
local function path_absent(path)
    local file, _, code = io.open(path, "rb")
    if file then file:close(); return false end
    return code == 2 -- ENOENT; fail closed on permissions or unknown errors
end

function Save.can_write_new(slot)
    if type(slot) ~= "string" then return nil, "invalid_new_world" end
    if not sys or not sys.load or not sys.save or not io or not io.open then
        return nil, "new_world_storage_unavailable"
    end
    for _, name in ipairs({slot, save_backup_slot(slot)}) do
        local ok, path = pcall(save_path, name)
        if not ok or not path_absent(path) or (path ~= name and not path_absent(name)) then
            return nil, "new_world_slot_not_empty"
        end
        local existing, reason = raw_save_load(name)
        if existing or reason ~= "save_not_found" then return nil, "new_world_slot_not_empty" end
    end
    return true
end

function Save.write_new(world, slot)
    if not has_current_world(world) then return nil, "invalid_new_world" end
    local available, reason = Save.can_write_new(slot)
    if not available then return nil, reason end
    local saved, failure = Save.save(world, slot)
    if not saved then return nil, failure end
    local ok, raw = pcall(function() return sys.load(save_path(slot)) end)
    if not ok or not raw or not has_current_world(raw) or raw.meta.save_revision ~= 2 then
        return nil, "new_world_readback_failed"
    end
    local loaded = safe_validate_saved_world(raw)
    if not loaded then return nil, "new_world_readback_failed" end
    local function equal(a,b)
        if type(a) ~= type(b) then return false end
        if type(a) ~= "table" then return a == b end
        for key,value in pairs(a) do if not equal(value,b[key]) then return false end end
        for key in pairs(b) do if a[key] == nil then return false end end
        return true
    end
    if not equal(world,loaded) then return nil, "new_world_readback_mismatch" end
    return loaded
end

EON.Save = Save

return EON
