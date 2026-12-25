local SpeciesNames=require "scripts.species_names"
local M = {}
local Civilization = require "scripts.civilization"
local Politics = require "scripts.politics"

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
        elseif layer == "disease" then
            value = clamp(region.disease_pressure or 0, 0, 1)
            maximum = math.max(maximum, value)
        elseif layer == "competition" then
            value = clamp(region.competition_pressure or 0, 0, 1)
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

-- Only live links from the last five completed years are painted on the globe.
-- The ledger is historical and its endpoint direction is ambiguous for mixed goods.
function M.recent_trade_links(world, limit)
    local c = world.civilization
    local politics = c and c.politics
    local ledger = politics and politics.trade_routes or {}
    local year = world.meta.year or 0
    local cutoff = year - 4
    local settlements, seen, links = {}, {}, {}
    for _, settlement in ipairs(c and c.settlements or {}) do
        if settlement.population > 0 then settlements[settlement.id] = settlement.region_id end
    end
    for i = #ledger, 1, -1 do
        local route = ledger[i]
        if type(route.year) == "number" and route.year >= cutoff and route.year <= year then
            local a, b = settlements[route.from], settlements[route.to]
            if a and b and a ~= b then
                local first, last = math.min(a,b), math.max(a,b)
                seen[first] = seen[first] or {}
                if not seen[first][last] then
                    seen[first][last] = true
                    links[#links+1] = {first = first, last = last, year = route.year}
                    if #links >= (limit or 12) then break end
                end
            end
        end
    end
    return links
end

-- Read-only current relations. An initialized neutral pair does not imply contact.
function M.diplomacy_pairs(world)
    local c = world.civilization or {}
    local politics = c.politics or {}
    local regions = world.planet.map.regions
    local living, homes, events, out = {}, {}, {}, {}
    for _, society in ipairs(c.societies or {}) do
        if not society.extinct and society.population > 0 then living[society.id] = society end
    end
    for _, home in ipairs(c.settlements or {}) do
        local id = home.civilization_id
        local best = homes[id]
        if living[id] and home.population > 0 and regions[home.region_id] and
            (not best or home.population > best.population or
                (home.population == best.population and home.region_id < best.region_id)) then
            homes[id] = home
        end
    end
    local ledger = politics.events or {}
    for i = #ledger, 1, -1 do
        local e = ledger[i]
        if living[e.a_id] and living[e.b_id] and e.a_id ~= e.b_id and
            (e.kind == "war" or e.kind == "peace" or e.kind == "alliance") and e.year <= world.meta.year then
            local a, b = e.a_id, e.b_id
            if a > b then a, b = b, a end
            events[a] = events[a] or {}
            events[a][b] = events[a][b] or e
        end
    end
    for _, relation in pairs(politics.relations or {}) do
        local a, b = relation.a_id, relation.b_id
        if a and b and a ~= b and living[a] and living[b] and homes[a] and homes[b] then
            if a > b then a, b = b, a end
            out[#out + 1] = {
                a = living[a], b = living[b], home_a = homes[a], home_b = homes[b],
                treaty = relation.treaty, event = events[a] and events[a][b],
                trade_year = relation.last_trade_year,
            }
        end
    end
    table.sort(out, function(a, b)
        if a.a.id == b.a.id then return a.b.id < b.b.id end
        return a.a.id < b.a.id
    end)
    return out
end

-- Entry from a settlement panorama, not a claim that two polities met.
-- Stay with the pictured polity. Among its existing pairs prefer the most
-- recently recorded exchange/treaty event; stable pair order breaks ties.
function M.diplomacy_entry(list, id, year)
    if type(id)~="string" or id=="" then return 1 end
    local best,recent=nil,-1
    local function dated(n)
        if type(n)=="number" and n%1==0 and n>=1 and type(year)=="number" and n<=year then return n end
        return 0
    end
    for i,pair in ipairs(list) do
        if pair.a.id==id or pair.b.id==id then
            local date=math.max(dated(pair.trade_year),dated(pair.event and pair.event.year))
            if date>recent then best,recent=i,date end
        end
    end
    return best or 1 -- the existing planet-wide directory stays available
end

-- Use only recorded history and current life in an empty society view.
-- Neither an extinct polity nor a legacy headcount can prove the fate of a species.
function M.civilization_empty(world)
    local c=world.civilization or {}
    if #(c.societies or {})>0 then return "historical" end
    if (c.legacy_population or 0)>0 then return "legacy" end
    if world.planetary and world.planetary.had_civilization==true then return "historical" end
    for _,species in ipairs(world.planet.biosphere.species or {}) do
        if not species.extinct and (species.total_population or 0)>0 then return "biosphere" end
    end
    return "unobserved"
end

function M.civilization_summary(world, region_index)
    local c = world.civilization
    local region = world.planet.map.regions[region_index]
    if not c or not region then return nil end
    local settlement, society = Civilization.region(world, region_index)
    return {population=c.population, living_societies=c.living_societies, settlement_count=c.settlement_count,
        era_name=c.era_name, settlement=settlement, society=society, minerals=region.minerals,
        pollution=region.pollution, warming=world.planet.climate.civilization_warming,
        politics=settlement and Politics.summary(world,society.id) or nil,
        trade_routes=#(c.politics and c.politics.trade_routes or {}),
        diplomatic_events=#(c.politics and c.politics.events or {})}
end

-- Read-only current membership for the pictured society. No new map
-- sites, inferred density or historical/empty colonies enter this list.
function M.civilization_sites(world,society,region_id)
    local rows={}
    if not society or society.extinct or not (society.population and society.population>0) then return rows end
    local c,regions=world.civilization,world.planet.map.regions
    -- Match Civilization.region's current positive record/owner in one pass.
    local owner
    for _,v in ipairs(c.societies or {}) do if v.id==society.id then owner=v;break end end
    if owner~=society then return rows end
    local current={}
    for _,town in ipairs(c.settlements or {}) do
        if town.population>0 and regions[town.region_id] then current[town.region_id]=town end
    end
    for id,town in pairs(current) do
        if town.civilization_id==society.id then
            rows[#rows+1]={region=regions[id],town=town,selected=id==region_id}
        end
    end
    table.sort(rows,function(a,b)
        if a.selected~=b.selected then return a.selected end
        if a.town.population~=b.town.population then return a.town.population>b.town.population end
        return a.region.id<b.region.id
    end)
    return rows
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
        elevation = region.elevation,
        moisture = region.moisture or 0,
        fertility = region.fertility or 0,
        biomass = region.biomass or 0,
        capacity = region.capacity or 0,
        total_population = sum_population(biosphere, region_index),
        species_id = species and species.id or nil,
        species_name = species and SpeciesNames.display(world.meta.seed,species) or nil,
        species_population = species and (species.populations[region_index] or 0) or 0,
        migration_in = species and species.migration_in and (species.migration_in[region_index] or 0) or 0,
        migration_out = species and species.migration_out and (species.migration_out[region_index] or 0) or 0,
        climate_mean_temperature = region.climate_mean_temperature or region.temperature or 0,
        climate_mean_moisture = region.climate_mean_moisture or region.moisture or 0,
        disturbance = region.disturbance or 0,
        competition_pressure = region.competition_pressure or 0,
        disease_pressure = region.disease_pressure or 0,
        parasite_pressure = region.parasite_pressure or 0,
        symbiosis = region.symbiosis or 0,
        niche_pressure = region.niche_pressure or 0,
        disaster_type = region.disaster_type,
        season = world.planet.climate and world.planet.climate.season or "Весна",
        biome_transition = region.biome_transition,
        recovery_active = biosphere.recovery_state and biosphere.recovery_state.active or false,
        recovery_progress = biosphere.recovery_state and biosphere.recovery_state.progress or 0,
        species_count = #biosphere.species,
        living_species = biosphere.living_species or 0
    }
end

-- The illustrated habitat follows the largest living population, not a random tile.
function M.species_home(world, species)
    local map = world and world.planet and world.planet.map
    if not map or not species or species.extinct then return nil end
    local best_region, best_population = nil, 0
    for index, population in ipairs(species.populations or {}) do
        if population > best_population and map.regions[index] then
            best_region, best_population = map.regions[index], population
        end
    end
    return best_region
end

-- One representative per occupied biome, ranked by local population.
-- Keep the home region available even for a sparse remnant below the UI threshold.
function M.species_habitats(world, species)
    local home = M.species_home(world, species)
    if not home then return {} end
    local regions = world.planet.map.regions
    local by_biome = { [home.biome] = home }
    local populations = species.populations
    for index, population in ipairs(populations) do
        local region = regions[index]
        if population > .5 and region and region.biome then
            local prior = by_biome[region.biome]
            if not prior or population > populations[prior.id] then
                by_biome[region.biome] = region
            end
        end
    end
    local result = {}
    for _, region in pairs(by_biome) do result[#result+1] = region end
    table.sort(result, function(a,b)
        local pa,pb = populations[a.id],populations[b.id]
        return pa > pb or (pa == pb and a.id < b.id)
    end)
    return result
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
                parent_species_id = species.parent_species_id,
                lineage_id = species.lineage_id or species.id,
                generation = species.generation or 0,
                year = species.origin_year or 0,
                label = SpeciesNames.display(world.meta.seed,species)
            }
        end
    end

    local events = {}
    local mutations = biosphere.mutation_log or {}
    local first = math.max(1, #mutations - (limit or 24) + 1)
    for index = first, #mutations do
        local event = mutations[index]
        local species = species_lookup[event.species_id]
        if species and (not species_id or event.species_id == species_id) then
            events[#events + 1] = {
                kind = event.kind == "adaptation" and "adaptation" or "mutation",
                species_id = event.species_id,
                parent_lineage_id = event.parent_lineage_id or event.species_id,
                lineage_id = event.lineage_id or (event.parent_lineage_id or event.species_id) ..
                    "/legacy-" .. tostring(event.year or index) .. "-" .. tostring(index),
                generation = event.generation or (species.generation or 1),
                year = event.year or 0,
                trait = event.trait or "unknown",
                from = event.from or 0,
                to = event.to or 0,
                label = SpeciesNames.display(world.meta.seed,species) .. " · " .. tostring(event.trait or "признак")
            }
        end
    end

    local speciations = biosphere.speciation_log or {}
    for index = 1, #speciations do
        local event = speciations[index]
        if not species_id or event.parent_species_id == species_id or event.child_species_id == species_id then
            local child = species_lookup[event.child_species_id]
            events[#events + 1] = {
                kind = "speciation",
                species_id = event.child_species_id,
                parent_species_id = event.parent_species_id,
                parent_lineage_id = event.parent_lineage_id,
                lineage_id = event.child_lineage_id,
                generation = child and child.generation or 1,
                year = event.year or 0,
                transferred_population = event.transferred_population or 0,
                reason = event.reason or "разделение линии",
                label = SpeciesNames.display(world.meta.seed,child or event.child_species_id)
            }
        end
    end

    table.sort(events, function(a, b)
        if a.year == b.year then
            if a.kind == "speciation" then return false end
            if b.kind == "speciation" then return true end
            return tostring(a.trait) < tostring(b.trait)
        end
        return a.year < b.year
    end)
    local event_limit = limit or 24
    local start = math.max(1, #events - event_limit + 1)
    for index = start, #events do result[#result + 1] = events[index] end
    return result
end

function M.latest_speciations(world, limit)
    local result = {}
    if not world or not world.planet or not world.planet.biosphere then return result end
    local events = world.planet.biosphere.speciation_log or {}
    for index = #events, 1, -1 do
        result[#result + 1] = events[index]
        if #result >= (limit or 8) then break end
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


-- Combine repeated seasonal moves into directed corridors for the map overlay.
function M.migration_routes(world, limit, region_id)
    local routes, by_source = {}, {}
    local biosphere = world and world.planet and world.planet.biosphere
    for _, event in ipairs((biosphere and biosphere.last_migration_events) or {}) do
        local source, target, amount = event.from_region, event.to_region, tonumber(event.amount)
        if source and target and source ~= target and
            (not region_id or source == region_id or target == region_id) and
            amount and amount > 0 and amount < math.huge then
            local outgoing = by_source[source] or {}
            by_source[source] = outgoing
            local route = outgoing[target]
            if not route then
                route = { from_region = source, to_region = target, amount = 0 }
                outgoing[target] = route
                routes[#routes + 1] = route
            end
            route.amount = route.amount + amount
        end
    end
    table.sort(routes, function(a, b)
        if a.amount ~= b.amount then return a.amount > b.amount end
        if a.from_region ~= b.from_region then return a.from_region < b.from_region end
        return a.to_region < b.to_region
    end)
    for i = #routes, (limit or 10) + 1, -1 do routes[i] = nil end
    return routes
end

return M
