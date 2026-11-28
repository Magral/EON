local M = {}

local function clamp(value, minimum, maximum)
    return math.max(minimum, math.min(maximum, value))
end

local function find_species(biosphere, species_id)
    if not biosphere or not biosphere.species then return nil end
    for index = 1, #biosphere.species do
        if biosphere.species[index].id == species_id then
            return biosphere.species[index]
        end
    end
    return nil
end

local function sum_population(biosphere, region_index)
    local total = 0
    for index = 1, #biosphere.species do
        total = total + math.max(0, biosphere.species[index].populations[region_index] or 0)
    end
    return total
end

function M.layer_values(world, layer, species_id)
    local values = {}
    if not world or not world.planet or not world.planet.map then return values, 0 end

    local map = world.planet.map
    local biosphere = world.planet.biosphere
    local species = find_species(biosphere, species_id)
    local maximum = 0

    for index = 1, #map.regions do
        local region = map.regions[index]
        local value = 0

        if layer == "biome" then
            value = region.biome
        elseif layer == "temperature" then
            value = clamp(region.temperature or 0, 0, 1)
        elseif layer == "moisture" then
            value = clamp(region.moisture or 0, 0, 1)
        elseif layer == "biomass" then
            value = clamp(region.biomass or 0, 0, 1)
        elseif layer == "species" then
            value = species and (species.populations[index] or 0) / math.max(1, region.capacity or 1) or 0
            value = clamp(value, 0, 1)
        elseif layer == "disaster" then
            value = clamp(region.disturbance or 0, 0, 1)
            maximum = math.max(maximum, value)
        elseif layer == "migration" then
            if species then
                value = (species.migration_in and species.migration_in[index] or 0) +
                    (species.migration_out and species.migration_out[index] or 0)
            else
                for species_index = 1, #biosphere.species do
                    local current = biosphere.species[species_index]
                    value = value + (current.migration_in and current.migration_in[index] or 0) +
                        (current.migration_out and current.migration_out[index] or 0)
                end
            end
            maximum = math.max(maximum, value)
        end

        values[index] = value
    end

    if layer == "migration" and maximum > 0 then
        for index = 1, #values do
            values[index] = clamp(values[index] / maximum, 0, 1)
        end
    end

    return values, maximum
end

function M.region_summary(world, region_index, species_id)
    if not world or not world.planet or not world.planet.map then return nil end
    local region = world.planet.map.regions[region_index]
    if not region then return nil end

    local biosphere = world.planet.biosphere
    local species = find_species(biosphere, species_id)
    return {
        id = region.id,
        biome = region.biome,
        temperature = region.temperature or 0,
        moisture = region.moisture or 0,
        fertility = region.fertility or 0,
        biomass = region.biomass or 0,
        capacity = region.capacity or 0,
        total_population = sum_population(biosphere, region_index),
        species_id = species and species.id or nil,
        species_name = species and species.name or nil,
        species_population = species and (species.populations[region_index] or 0) or 0,
        migration_in = species and species.migration_in and (species.migration_in[region_index] or 0) or 0,
        migration_out = species and species.migration_out and (species.migration_out[region_index] or 0) or 0,
        climate_mean_temperature = region.climate_mean_temperature or region.temperature or 0,
        climate_mean_moisture = region.climate_mean_moisture or region.moisture or 0,
        disturbance = region.disturbance or 0,
        disaster_type = region.disaster_type,
        season = world.planet.climate and world.planet.climate.season or "Весна",
        biome_transition = region.biome_transition
    }
end

function M.population_series(world, species_id, limit)
    local result = {}
    if not world or not world.planet or not world.planet.biosphere then return result end

    local biosphere = world.planet.biosphere
    local history = biosphere.statistics_history or {}
    local first = math.max(1, #history - (limit or 48) + 1)

    for index = first, #history do
        local item = history[index]
        local value = item.total_population or 0
        if species_id then
            value = item.species_populations and item.species_populations[species_id] or 0
        end
        result[#result + 1] = { year = item.year or 0, value = value }
    end

    if #result == 0 then
        local species = find_species(biosphere, species_id)
        result[1] = {
            year = biosphere.year or world.meta.year or 0,
            value = species and species.total_population or biosphere.total_population or 0
        }
    end

    return result
end

function M.evolution_tree(world, species_id, limit)
    local result = {}
    if not world or not world.planet or not world.planet.biosphere then return result end

    local biosphere = world.planet.biosphere
    local species_lookup = {}
    for index = 1, #biosphere.species do
        local species = biosphere.species[index]
        species_lookup[species.id] = species
        if not species_id or species.id == species_id then
            result[#result + 1] = {
                kind = "root",
                species_id = species.id,
                lineage_id = species.id,
                generation = 0,
                year = 0,
                label = species.name or species.id
            }
        end
    end

    local events = biosphere.mutation_log or {}
    local first = math.max(1, #events - (limit or 24) + 1)
    for index = first, #events do
        local event = events[index]
        local species = species_lookup[event.species_id]
        if species and (not species_id or event.species_id == species_id) then
            local parent = event.parent_lineage_id or event.species_id
            local lineage = event.lineage_id or (parent .. "/legacy-" .. tostring(event.year or index) .. "-" .. tostring(index))
            result[#result + 1] = {
                kind = "mutation",
                species_id = event.species_id,
                parent_lineage_id = parent,
                lineage_id = lineage,
                generation = event.generation or (species.generation or 1),
                year = event.year or 0,
                trait = event.trait or "unknown",
                from = event.from or 0,
                to = event.to or 0,
                label = (species.name or species.id) .. " · " .. tostring(event.trait or "признак")
            }
        end
    end

    return result
end

function M.climate_series(world, limit)
    local result = {}
    if not world or not world.planet or not world.planet.biosphere then return result end
    local history = world.planet.biosphere.statistics_history or {}
    local first = math.max(1, #history - (limit or 48) + 1)
    for index = first, #history do
        local item = history[index]
        result[#result + 1] = {
            year = item.year or 0,
            temperature = item.climate_temperature or 0,
            moisture = item.climate_moisture or 0,
            disasters = item.disaster_count or 0,
            extinctions = item.extinction_count or 0
        }
    end
    return result
end

function M.latest_disasters(world, limit)
    local result = {}
    if not world or not world.planet or not world.planet.climate then return result end
    local events = world.planet.climate.disaster_log or {}
    for index = #events, 1, -1 do
        result[#result + 1] = events[index]
        if #result >= (limit or 8) then break end
    end
    return result
end

function M.latest_biome_changes(world, limit)
    local result = {}
    if not world or not world.planet or not world.planet.climate then return result end
    local events = world.planet.climate.biome_change_log or {}
    for index = #events, 1, -1 do
        result[#result + 1] = events[index]
        if #result >= (limit or 8) then break end
    end
    return result
end

function M.latest_migrations(world, species_id, limit)
    local result = {}
    if not world or not world.planet or not world.planet.biosphere then return result end
    local events = world.planet.biosphere.last_migration_events or {}

    for index = #events, 1, -1 do
        local event = events[index]
        if not species_id or event.species_id == species_id then
            result[#result + 1] = event
            if #result >= (limit or 8) then break end
        end
    end
    return result
end

return M
