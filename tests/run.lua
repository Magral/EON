package.path = "./?.lua;./?/init.lua;" .. package.path

local EON = require "scripts.eon"
local Observatory = require "scripts.observatory"
local PlanetMap = require "scripts.planet_map"
local ProceduralIdentity = require "scripts.procedural_identity"
local SpeciesPortrait = require "scripts.species_portrait"
local SettlementArt = require "scripts.settlement_art"
local WorldSlots = require "scripts.world_slots"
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

test("dry inland relief has seamless joins and preserves wet terraces", require("tests.pixel_relief").run)
test("local material card distinguishes geology, annual extraction and available stock", require("tests.settlement_materials_view").run)
test("aquatic settlement reefs grow deterministically within open water", require("tests.pixel_reef").run)
test("compact settlement foundations stay on supported dry terrain", require("tests.pixel_slope_plots").run)

test("вид: местообитания включают только области с реальной популяцией", function()
    local world=EON.WorldGen.generate(7600193)
    local species
    for _, item in ipairs(world.planet.biosphere.species) do
        if item.id=="apex" then species=item; break end
    end
    local habitats=Observatory.species_habitats(world,species)
    local seen={}
    check(#habitats>1 and habitats[1]==Observatory.species_home(world,species))
    for _,region in ipairs(habitats) do
        check(not seen[region.biome] and species.populations[region.id]>.5)
        seen[region.biome]=region.id
    end
    check(seen.tundra==9 and seen.alpine==27)
    check(#Observatory.species_habitats(world,{extinct=true,populations=species.populations})==0)
end)

local function near(a, b, epsilon)
    return math.abs(a - b) <= (epsilon or 0.0000001)
end

local function clone(value)
    if type(value) ~= "table" then return value end
    local copy = {}
    for key, item in pairs(value) do copy[key] = clone(item) end
    return copy
end

local function validate(world)
    check(world.meta.schema_version == 2, "schema must be 2")
    check(#world.planet.map.regions == 128, "map must contain 128 regions")
    check(#world.planet.biosphere.species >= 8 and #world.planet.biosphere.species <= 32,
        "species count outside the dynamic ecosystem limit")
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

test("seeded cognitive traits vary by world without losing determinism", function()
    local a, b, other = EON.WorldGen.generate(818181), EON.WorldGen.generate(818181), EON.WorldGen.generate(818182)
    local keys = {"communication", "memory", "learning", "sociality", "manipulation", "senses"}
    local varied = false
    for index, species in ipairs(a.planet.biosphere.species) do
        for _, key in ipairs(keys) do
            local av = species.traits[key]
            check(av >= 0 and av <= 1, "cognitive trait outside [0,1]")
            check(near(av, b.planet.biosphere.species[index].traits[key]), "same seed changed cognition")
            if not near(av, other.planet.biosphere.species[index].traits[key]) then varied = true end
        end
    end
    check(varied, "cognitive genomes ignored the world seed")
end)

test("legacy species receive safe cognitive defaults", function()
    local species = EON.Species.create()[1]
    species.traits = {}
    species.founder_traits = {}
    EON.Ecology.init_species(species, 0, false)
    for _, key in ipairs({"communication", "memory", "learning", "sociality", "manipulation", "senses"}) do
        check(species.traits[key] >= 0 and species.traits[key] <= 1, "legacy cognitive trait was not migrated")
        check(species.founder_traits[key] == species.traits[key], "founder cognition diverged during migration")
    end
end)

test("planet map is reproducible and has connected regions", function()
    local a, b = EON.WorldGen.generate(1001), EON.WorldGen.generate(1001)
    check(a.planet.profile.water_inventory == b.planet.profile.water_inventory and
        a.planet.profile.geological_activity == b.planet.profile.geological_activity and
        a.planet.profile.insolation == b.planet.profile.insolation, "planet profile seed mismatch")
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

test("planet profile drives version 3 geography and stays in supported ranges", function()
    local world = EON.WorldGen.generate(43119)
    local profile = world.planet.profile
    check(profile and profile.version == 1, "profile version missing")
    check(profile.water_inventory >= 0.30 and profile.water_inventory <= 0.70, "water inventory out of range")
    check(profile.geological_activity >= 0.15 and profile.geological_activity <= 0.85,
        "geological activity out of range")
    check(profile.insolation >= 0.65 and profile.insolation <= 0.90, "insolation out of range")
    check(profile.atmosphere_density >= 0.45 and profile.atmosphere_density <= 0.90,
        "atmosphere density out of range")
    check(profile.greenhouse_strength >= 0.20 and profile.greenhouse_strength <= 0.80,
        "greenhouse strength out of range")
    local expected_sea = math.max(0.40, math.min(0.46, 0.37 + profile.water_inventory * 0.12))
    for _, region in ipairs(world.planet.map.regions) do
        check(near(region.ocean_threshold, expected_sea), "water inventory did not set sea level")
        check(region.geological_activity >= 0 and region.geological_activity <= 1,
            "regional geology out of range")
        check(region.temperature >= 0 and region.temperature <= 1, "profile climate outside [0,1]")
        check(region.moisture >= 0 and region.moisture <= 1, "profile moisture outside [0,1]")
    end
end)

test("planet profile and map remain deterministic for 1000 seeds", function()
    local fingerprints = {}
    for seed = 900000, 900999 do
        local map, profile = EON.WorldGen.map_for_seed(seed)
        check(profile and profile.version == 1, "profile generator omitted a seed")
        local regions = {}
        local reached = { [1] = true }
        local queue, cursor = { 1 }, 1
        for index, region in ipairs(map.regions) do
            check(region.id == index, "profile map region IDs are not contiguous")
            for _, neighbor in ipairs(region.neighbors) do
                check(map.regions[neighbor] ~= nil, "profile map has a missing neighbor")
            end
            check(region.elevation >= 0 and region.elevation <= 1, "profile elevation outside [0,1]")
            check(region.temperature >= 0 and region.temperature <= 1, "profile temperature outside [0,1]")
            check(region.moisture >= 0 and region.moisture <= 1, "profile moisture outside [0,1]")
            regions[index] = region.biome .. ":" .. string.format("%.3f", region.elevation) .. ":" ..
                string.format("%.3f", region.temperature) .. ":" .. string.format("%.3f", region.moisture)
        end
        while cursor <= #queue do
            local region = map.regions[queue[cursor]]
            for _, neighbor in ipairs(region.neighbors) do
                if not reached[neighbor] then
                    reached[neighbor] = true
                    queue[#queue + 1] = neighbor
                end
            end
            cursor = cursor + 1
        end
        check(#queue == 128, "profile map contains disconnected regions")
        fingerprints[table.concat(regions, "|")] = true
    end
    local count = 0
    for _ in pairs(fingerprints) do count = count + 1 end
    check(count >= 990, "fewer than 990 unique planet maps across 1000 seeds: " .. count)
end)

test("legacy generator version 2 keeps its independent deterministic map", function()
    local first = EON.WorldGen.generate(515151, 2)
    local second = EON.WorldGen.generate(515151, 2)
    check(first.meta.generator_version == 2 and first.planet.profile == nil, "legacy world changed generator contract")
    local baseline = first.planet.map.regions[1]
    check(baseline.biome == "alpine" and near(baseline.elevation, 0.9415131481461894) and
        near(baseline.temperature, 0.2500156291027116) and near(baseline.moisture, 0.4194034896459463),
        "generator v2 trajectory changed from its saved baseline")
    for index, region in ipairs(first.planet.map.regions) do
        local repeated = second.planet.map.regions[index]
        check(region.biome == repeated.biome and near(region.elevation, repeated.elevation),
            "legacy generator v2 map changed for the same seed")
        check(near(region.temperature, repeated.temperature) and near(region.moisture, repeated.moisture),
            "legacy generator v2 climate changed for the same seed")
    end
end)

test("planet surface texture is seeded, shaded and transparent", function()
    local world = EON.WorldGen.generate(104729)
    local colors = {}
    for index, region in ipairs(world.planet.map.regions) do
        colors[index] = region.biome == "ocean"
            and { r = 0.025, g = 0.16, b = 0.38 }
            or { r = 0.20, g = 0.52, b = 0.26 }
    end

    local ocean = { r = 0.025, g = 0.16, b = 0.38 }
    local first = PlanetMap.rasterize(world.planet.map.regions, colors, 104729, 64, 32, ocean, true)
    local repeat_image = PlanetMap.rasterize(world.planet.map.regions, colors, 104729, 64, 32, ocean, true)
    local other_seed = PlanetMap.rasterize(world.planet.map.regions, colors, 104730, 64, 32, ocean, true)
    check(#first == 64 * 32 * 4, "surface image has the wrong RGBA size")
    check(first == repeat_image, "surface texture changed for the same seed")
    check(first ~= other_seed, "surface detail did not respond to a different seed")
    check(string.byte(first, 4) == 0, "outside of the planetary disc must stay transparent")
    check(string.byte(first, ((16 * 64 + 32) * 4) + 4) > 240, "planet center must be opaque")
end)

test("procedural planet palette is deterministic, climate-aware and seed-isolated", function()
    local world = EON.WorldGen.generate(490122)
    local rng_state = world.rng_states.biosphere
    local first = ProceduralIdentity.planet(world)
    local repeat_identity = ProceduralIdentity.planet(world)
    check(first.signature == repeat_identity.signature, "same planet changed its palette signature")
    check(first.palette_id == repeat_identity.palette_id, "same seed changed its palette family")
    for biome, color in pairs(first.biome_colors) do
        local repeat_color = repeat_identity.biome_colors[biome]
        check(repeat_color and near(color.r, repeat_color.r) and near(color.g, repeat_color.g) and
            near(color.b, repeat_color.b), "same planet changed a biome color")
        check(color.r >= 0 and color.r <= 1 and color.g >= 0 and color.g <= 1 and
            color.b >= 0 and color.b <= 1, "palette color is outside normalized range")
    end
    check(world.rng_states.biosphere == rng_state, "presentation palette consumed simulation RNG")

    local changed_regions = {}
    for index, region in ipairs(world.planet.map.regions) do
        changed_regions[index] = {
            biome = region.biome, temperature = 0.95, moisture = 0.08
        }
    end
    local changed_climate = ProceduralIdentity.planet({
        meta = { seed = world.meta.seed },
        planet = { map = { regions = changed_regions },
            climate = { global_temperature_anomaly = 0.7 } }
    })
    check(changed_climate.signature ~= first.signature, "palette ignored changed planetary climate")

    local families = {}
    for seed = 1, 12 do
        local identity = ProceduralIdentity.planet({ meta = { seed = seed }, planet = {} })
        families[identity.palette_id] = true
    end
    local family_count = 0
    for _ in pairs(families) do family_count = family_count + 1 end
    check(family_count > 1, "palette family ignored world seed variety")
end)

test("planet map supports explicit rectangular region grids", function()
    local regions, colors = {}, {}
    for index = 1, 8 do
        local ocean = index % 3 == 0
        regions[index] = {
            biome = ocean and "ocean" or "temperate_forest",
            elevation = 0.35 + (index % 4) * 0.12,
            temperature = 0.25 + (index % 5) * 0.13
        }
        colors[index] = ocean and { r = 0.04, g = 0.16, b = 0.38 }
            or { r = 0.16, g = 0.48, b = 0.28 }
    end
    local ocean_color = { r = 0.025, g = 0.16, b = 0.38 }
    local a = PlanetMap.rasterize(regions, colors, 77123, 64, 32, ocean_color, true,
        { columns = 4, rows = 2 })
    local b = PlanetMap.rasterize(regions, colors, 77123, 64, 32, ocean_color, true,
        { columns = 4, rows = 2 })
    check(#a == 64 * 32 * 4, "custom grid surface has the wrong RGBA size")
    check(a == b, "custom grid surface is not deterministic")
end)

test("procedural identity exposes a reusable climate palette API", function()
    local climate = { temperature = 0.63, moisture = 0.42, ocean_share = 0.31,
        temperature_anomaly = 0.08 }
    local a = ProceduralIdentity.palette(731, climate)
    local b = ProceduralIdentity.palette(731, climate)
    local c = ProceduralIdentity.palette(731, {
        temperature = 0.91, moisture = 0.12, ocean_share = 0.31,
        temperature_anomaly = 0.08
    })
    check(a.signature == b.signature and a.palette_id == b.palette_id,
        "same palette input changed its identity")
    check(a.signature ~= c.signature, "palette ignored changed climate")
    check(a.biome_colors.ocean and a.biome_colors.desert and a.biome_colors.alpine,
        "palette omitted a biome color")
end)

test("species habitat illustration selects the densest occupied biome", function()
    local regions = {{biome="ocean"}, {biome="grassland"}, {biome="tundra"}}
    local world = {planet={map={regions=regions}}}
    local species = {populations={1,4,4}}
    check(Observatory.species_home(world, species) == regions[2], "expected stable first tie")
    species.populations[3] = 9
    check(Observatory.species_home(world, species) == regions[3], "portrait should follow the main population")
    species.extinct = true
    check(Observatory.species_home(world, species) == nil, "extinct species has no live habitat")
end)

test("species portraits are deterministic and habitat-aware", function()
    local traits = { thermal_optimum = 0.61, defense = 0.48, attack = 0.32, senses = 0.74 }
    local land = { id = "visual-test-producer", role = "producer", traits = traits,
        habitats = { ocean = 0.1 } }
    local ocean = { id = "visual-test-producer", role = "producer", traits = traits,
        habitats = { ocean = 1.0 } }
    local first = SpeciesPortrait.rasterize(land, 812)
    local repeat_image = SpeciesPortrait.rasterize(land, 812)
    local aquatic = SpeciesPortrait.rasterize(ocean, 812)
    check(#first == SpeciesPortrait.SIZE * SpeciesPortrait.SIZE * 4,
        "species portrait has the wrong RGBA size")
    check(first == repeat_image, "species portrait is not deterministic")
    local foreground = SpeciesPortrait.rasterize(land, 812, true)
    check(foreground == SpeciesPortrait.rasterize(land, 812, true) and #foreground == #first,
        "habitat portrait foreground is not deterministic")
    local opaque, blank = 0, 0
    for i = 4, #foreground, 4 do
        if foreground:byte(i) > 250 then opaque = opaque + 1 end
        if foreground:byte(i) == 0 and first:byte(i) > 250 then blank = blank + 1 end
    end
    check(opaque > 200 and blank > 200, "foreground must retain the organism and show the habitat")

    check(first ~= aquatic, "aquatic habitat did not change producer morphology")
    local predator = SpeciesPortrait.rasterize({
        id = "visual-test-predator", role = "predator",
        traits = { thermal_optimum = 0.4, defense = 0.7, attack = 0.9, senses = 0.8 },
        habitats = { ocean = 0.9 }
    }, 812)
    check(#predator == #first and predator ~= aquatic,
        "aquatic consumer portrait was not generated distinctly")
    local founder = { id = "fixture-root", role = "predator", traits = { defense = 0.25, attack = 0.4 } }
    local descendant = { id = "fixture-child", lineage_id = "fixture-root/S1/3", role = "predator",
        traits = { defense = 0.25, attack = 0.4 } }
    local inherited = SpeciesPortrait.rasterize(founder, 153)
    check(inherited == SpeciesPortrait.rasterize(descendant, 153),
        "descendant lost its founder's silhouette despite identical traits")
    descendant.traits.defense = 0.9
    check(inherited ~= SpeciesPortrait.rasterize(descendant, 153),
        "descendant silhouette ignored inherited trait changes")
end)

test("settlement art composes into land and water panoramas", function()
    local region = { id = 7, biome = "temperate_forest" }
    local color = { x = 0.34, y = 0.62, z = 0.41 }
    local sprite = SettlementArt.rasterize(919, region, 2, color, 5)
    local other = SettlementArt.rasterize(920, region, 2, color, 5)
    check(#sprite == SettlementArt.SIZE * SettlementArt.SIZE * 4,
        "settlement sprite has the wrong RGBA size")
    check(sprite ~= other, "settlement art ignored its seed")
    local background = string.rep(string.char(18, 30, 42, 255), 192 * 64)
    local land = SettlementArt.in_landscape(background, 192, 64, sprite, false)
    local water = SettlementArt.in_landscape(background, 192, 64, sprite, true)
    check(#land == #background and #water == #background,
        "settlement composition changed the panorama dimensions")
    check(land ~= background and water ~= background,
        "settlement composition did not draw onto the panorama")
    local polluted = SettlementArt.in_landscape(background, 192, 64, sprite, false, .75)
    check(#polluted == #land and polluted ~= land and water ~= land,
        "pollution or water did not change the scenery")
    check(polluted == SettlementArt.in_landscape(background, 192, 64, sprite, false, .75),
        "settlement scenery is not deterministic")
    local large_sprite = SettlementArt.rasterize(919, region, 2, color, 5, 96)
    local wide = PlanetMap.landscape(region, {r=.34, g=.62, b=.41}, 919, 384, 160)
    local close = SettlementArt.in_landscape(wide, 384, 160, large_sprite, true, .5, 96)
    check(#wide == 384*160*4 and #close == #wide and close ~= wide,
        "close settlement view has incorrect artwork dimensions")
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
    check(world.meta.generator_version == 6, "new world generator version missing")
    check(world.planet.profile and world.planet.profile.version == 1, "new planet profile missing")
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
    local legacy = EON.WorldGen.generate(424242, 2)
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
        load = function(slot) return clone(storage[slot]) end
    }
    local world = EON.WorldGen.generate(321)
    local ok, reason = EON.Save.save(world, "test_slot")
    check(ok, "save failed: " .. tostring(reason))
    local loaded, load_reason = EON.Save.load("test_slot")
    check(loaded ~= nil, "load failed: " .. tostring(load_reason))
    check(loaded.meta.seed == 321, "loaded seed mismatch")
    check(loaded.meta.generator_version == 6 and loaded.planet.profile.version == 1,
        "planet profile was lost in save round trip")
    _G.sys = previous_sys
end)

test("save integrity detects corruption and restores the previous backup", function()
    local previous_sys = _G.sys
    local storage = {}
    _G.sys = {
        save = function(slot, value) storage[slot] = clone(value); return true end,
        load = function(slot) return clone(storage[slot]) end
    }
    local first = EON.WorldGen.generate(13579)
    local second = EON.WorldGen.generate(24680)
    check(EON.Save.save(first, "integrity_slot"), "first save failed")
    check(storage.integrity_slot.meta.save_revision == 2, "save revision was not advanced")
    check(type(storage.integrity_slot.meta.integrity_checksum) == "string", "save checksum missing")
    check(EON.Save.save(second, "integrity_slot"), "second save failed")
    check(storage.integrity_slot_backup.meta.seed == 13579, "previous save was not backed up")
    storage.integrity_slot.meta.year = 987654
    local loaded, reason = EON.Save.load("integrity_slot")
    check(loaded ~= nil, "backup recovery failed: " .. tostring(reason))
    check(loaded.meta.seed == 13579, "recovery returned the wrong world")
    check(loaded.meta.recovered_from_backup, "backup recovery was not recorded")
    check(storage.integrity_slot.meta.seed == 13579 and not storage.integrity_slot.meta.recovered_from_backup,
        "recovered backup was not restored as the primary save")
    _G.sys = previous_sys
end)

test("failed primary save leaves the last valid save intact", function()
    local previous_sys = _G.sys
    local storage, fail_primary = {}, false
    _G.sys = {
        save = function(slot, value)
            if fail_primary and slot == "preserve_slot" then return false, "simulated_write_failure" end
            storage[slot] = clone(value)
            return true
        end,
        load = function(slot) return clone(storage[slot]) end
    }
    local first, second = EON.WorldGen.generate(31415), EON.WorldGen.generate(92653)
    check(EON.Save.save(first, "preserve_slot"), "initial save failed")
    fail_primary = true
    local saved, reason = EON.Save.save(second, "preserve_slot")
    check(not saved and reason == "simulated_write_failure", "primary failure was not reported")
    local loaded = EON.Save.load("preserve_slot")
    check(loaded and loaded.meta.seed == 31415, "failed write replaced the last valid save")
    _G.sys = previous_sys
end)

test("failed backup write prevents replacing the current save", function()
    local previous_sys = _G.sys
    local storage, fail_backup = {}, false
    _G.sys = {
        save = function(slot, value)
            if fail_backup and slot == "protected_slot_backup" then return false, "simulated_backup_failure" end
            storage[slot] = clone(value)
            return true
        end,
        load = function(slot) return clone(storage[slot]) end
    }
    local first, second = EON.WorldGen.generate(11223), EON.WorldGen.generate(44556)
    check(EON.Save.save(first, "protected_slot"), "initial save failed")
    fail_backup = true
    local saved, reason = EON.Save.save(second, "protected_slot")
    check(not saved and reason == "simulated_backup_failure", "backup failure was not reported")
    local loaded = EON.Save.load("protected_slot")
    check(loaded and loaded.meta.seed == 11223, "backup failure allowed primary replacement")
    _G.sys = previous_sys
end)

test("archive accepts reproducible explicit seeds and rejects invalid values", function()
    check(WorldSlots.parse_seed("104729") == 104729, "valid seed rejected")
    check(WorldSlots.parse_seed("0") == nil, "zero seed accepted")
    check(WorldSlots.parse_seed("1.5") == nil, "fractional seed accepted")
    check(WorldSlots.parse_seed("2147483646") == nil, "out-of-range seed accepted")
    local left, right = EON.WorldGen.generate(104729), EON.WorldGen.generate(104729)
    check(left.meta.seed == right.meta.seed and left.planet.map.regions[1].biome == right.planet.map.regions[1].biome,
        "repeated seed produced different starting worlds")
end)

test("archive creates a selected world from the entered seed", function()
    local previous_sys = _G.sys
    local storage = {}
    _G.sys = {
        get_save_file = function(app, slot) return app .. ":" .. slot end,
        save = function(slot, value) storage[slot] = clone(value); return true end,
        load = function(slot) return clone(storage[slot]) end
    }
    local current = EON.WorldGen.generate(321)
    local entries = WorldSlots.list(1, current, false)
    check(entries[1].preview.profile.version == 1, "archive preview omitted the planetary profile")
    local regions = entries[1].preview.regions
    local ocean = 0
    for _, region in ipairs(regions) do
        if region.biome == "ocean" then ocean = ocean + 1 end
    end
    check(entries[1].preview.ocean_share == ocean / #regions, "archive ocean share must reflect map regions")
    local world, reason = WorldSlots.open(2, { active = 1, current = current, time = 500, seed = 777 })
    check(world ~= nil, "seeded archive creation failed: " .. tostring(reason))
    check(world.meta.seed == 777, "archive ignored entered seed")
    check(storage["eon:eon_world_2"].meta.seed == 777, "seeded world was not saved in selected slot")
    check(storage["eon:eon_world_2"].planet.profile.version == 1, "seeded archive save lost its profile")
    check(storage["eon:active_world"].index == 2, "active slot was not switched")
    _G.sys = previous_sys
end)

test("archive chapter belongs to the selected saved world and is bounded by its year", function()
    local previous_sys = _G.sys
    local storage = {}
    _G.sys = {
        get_save_file = function(app,slot) return app..":"..slot end,
        save = function(slot,value) storage[slot]=clone(value);return true end,
        load = function(slot) return clone(storage[slot]) end
    }
    local home,other=EON.WorldGen.generate(321),EON.WorldGen.generate(777)
    home.meta.year,other.meta.year=8,6
    home.chronicle.entries={{id=1,year=7,title="Запись активной планеты"}}
    other.chronicle.entries={{id=3,year=6,title="Поздняя запись сохранения"},
        {id=4,year=7,title="Событие будущего"},{id=2,year=6,title="Ранняя запись того же года"}}
    check(WorldSlots.save(2,other),"inactive archive save failed")
    local entries=WorldSlots.list(1,home,false)
    check(entries[1].preview.chapter.title=="Запись активной планеты","active entry lost its Chronicle")
    local row=entries[2].preview.chapter
    check(row.id==3 and row.year==6 and row.title=="Поздняя запись сохранения","archive borrowed the wrong or future chapter")
    check(entries[3].preview==nil and storage["eon:active_world"]==nil,"browsing created or activated a world")
    _G.sys=previous_sys
end)

test("archive preview cache never replaces reading a world from disk", function()
    local previous_sys = _G.sys
    local saved, reads = {}, {}
    _G.sys = {
        get_save_file = function(app, slot) return app .. ":" .. slot end,
        save = function(slot, value) saved[slot] = clone(value); return true end,
        load = function(slot)
            reads[slot] = (reads[slot] or 0) + 1
            return clone(saved[slot] or {})
        end
    }

    local current = EON.WorldGen.generate(321)
    local other = EON.WorldGen.generate(777)
    check(WorldSlots.save(2, other), "second slot did not save")
    local cache, slot = {}, "eon:eon_world_2"
    local first = WorldSlots.list(1, current, false, cache)
    local initial_reads = reads[slot]
    current.meta.year = 10
    local again = WorldSlots.list(1, current, false, cache)
    check(again[2] == first[2] and reads[slot] == initial_reads, "archive reread a healthy inactive slot")
    check(again[1].year == 10 and not cache[1] and not cache[3], "active or empty preview was cached")
    saved[slot].meta.integrity_checksum = "corrupt"
    local opened, reason = WorldSlots.open(2, {active=1, current=current, time=500})
    check(not opened and reason == "world_read_failed" and reads[slot] > initial_reads,
        "an inactive preview allowed a corrupted save to open")
    cache[2] = nil -- The GUI clears the preview after a failed open.
    local failed = WorldSlots.list(1, current, false, cache)
    check(failed[2].failed and not cache[2], "invalid slot retained a successful preview")

    check(WorldSlots.save(2, other), "could not restore the second slot")
    other.meta.year = 1
    check(WorldSlots.save(2, other), "could not make a valid backup")
    saved[slot].meta.integrity_checksum = "corrupt_again"
    local recovered = WorldSlots.list(1, current, false, cache)
    check(recovered[2].seed == 777 and recovered[2].year == 0 and not cache[2],
        "backup recovery should be displayed but verified again")
    local repaired = WorldSlots.list(1, current, false, cache)
    check(repaired[2].seed == 777 and cache[2], "repaired primary did not pass validation")
    local switched = WorldSlots.list(2, other, false, cache)
    check(switched[2].year == 1 and not cache[2], "new active slot reused a cached summary")
    _G.sys = previous_sys
end)

test("legacy schema migration marks the preserved generator trajectory", function()
    local legacy = EON.WorldGen.generate(31337, 2)
    legacy.meta.schema_version = 1
    legacy.meta.generator_version = nil
    local migrated, reason = EON.Save.migrate(legacy)
    check(migrated ~= nil, "legacy migration failed: " .. tostring(reason))
    check(migrated.meta.generator_version == 1, "legacy trajectory was not versioned")
    check(migrated.meta.seed == 31337, "legacy migration changed seed")
    local regenerated = EON.WorldGen.generate(31337, 2)
    regenerated.meta.schema_version = 1
    regenerated.meta.generator_version = nil
    regenerated.planet.map, regenerated.planet.biosphere = nil, nil
    migrated = EON.Save.migrate(regenerated)
    check(migrated.meta.generator_version == 2, "regenerated procedural state was not versioned")
end)

test("version 3 migration regenerates its seeded profile and geography", function()
    local expected = EON.WorldGen.generate(654321, 3)
    local world = clone(expected)
    world.planet.map, world.planet.biosphere = nil, nil
    local migrated, reason = EON.Save.migrate(world)
    check(migrated ~= nil, "version 3 regeneration failed: " .. tostring(reason))
    check(migrated.meta.generator_version == 3, "version 3 was downgraded during regeneration")
    check(migrated.planet.profile.version == expected.planet.profile.version, "profile version changed")
    for index, region in ipairs(expected.planet.map.regions) do
        local actual = migrated.planet.map.regions[index]
        check(region.biome == actual.biome and near(region.elevation, actual.elevation),
            "version 3 regenerated a different map")
    end
end)

test("version 4 seeds heritable physiology without changing old maps or initial populations", function()
    local seed = 818181
    local first, repeated, different = EON.WorldGen.generate(seed, 4), EON.WorldGen.generate(seed, 4),
        EON.WorldGen.generate(seed + 1, 4)
    local legacy = EON.WorldGen.generate(seed, 3)
    local recovered = clone(first)
    recovered.planet.biosphere = nil
    check(EON.Save.migrate(recovered) ~= nil, "v4 migration failed")
    check(recovered.meta.generator_version == 4, "v4 generation was downgraded during migration")
    local genes = { "attack", "defense", "immunity" }
    local varied = false
    for i, species in ipairs(first.planet.biosphere.species) do
        local old = legacy.planet.biosphere.species[i]
        check(old.role == species.role, "generation changed ecological role")
        for region, population in ipairs(old.populations) do
            check(near(species.populations[region], population), "new genes changed initial populations")
            check(first.planet.map.regions[region].biome == legacy.planet.map.regions[region].biome,
                "new genes changed the map")
        end
        for _, name in ipairs(genes) do
            local value = species.traits[name]
            check(value >= 0.05 and value <= 0.95 and near(value, species.founder_traits[name]),
                "invalid founder gene " .. name)
            check(near(value, repeated.planet.biosphere.species[i].traits[name]), "gene is not deterministic")
            check(near(old.traits[name], 0.5), "v3 generation changed a historical physiology trait")
            check(near(value, recovered.planet.biosphere.species[i].traits[name]), "migration changed founder gene")
            varied = varied or not near(value, different.planet.biosphere.species[i].traits[name])
        end
    end
    check(varied, "different seeds produced identical sets of genes")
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
    local competition_values = Observatory.layer_values(world, "competition")
    check(#biome_values == 128 and biome_values[1] == world.planet.map.regions[1].biome, "biome layer mismatch")
    check(#temperature_values == 128 and #moisture_values == 128, "climate layer size mismatch")
    check(#biomass_values == 128 and #species_values == 128 and #competition_values == 128,
        "biological or competition layer size mismatch")
    for index = 1, 128 do
        check(temperature_values[index] >= 0 and temperature_values[index] <= 1, "temperature outside [0,1]")
        check(moisture_values[index] >= 0 and moisture_values[index] <= 1, "moisture outside [0,1]")
        check(biomass_values[index] >= 0 and biomass_values[index] <= 1, "biomass outside [0,1]")
        check(species_values[index] >= 0 and species_values[index] <= 1, "species density outside [0,1]")
        check(competition_values[index] >= 0 and competition_values[index] <= 1, "competition pressure outside [0,1]")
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

test("map migration corridors aggregate direction and rank strongest routes", function()
    local world = { planet = { biosphere = { last_migration_events = {
        {from_region=1,to_region=16,amount=4}, {from_region=1,to_region=16,amount=3},
        {from_region=16,to_region=1,amount=6}, {from_region=8,to_region=9,amount=6},
        {from_region=1,to_region=1,amount=100}, {from_region=4,to_region=3,amount=-1}
    } } } }
    local routes = Observatory.migration_routes(world, 2)
    check(#routes == 2, "visible corridor limit was not enforced")
    check(routes[1].from_region == 1 and routes[1].to_region == 16 and routes[1].amount == 7,
        "seasonal moves through the seam were not summed")
    check(routes[2].from_region == 8 and routes[2].amount == 6, "equal flows lost stable ordering")
    check(#Observatory.migration_routes(world) == 3, "reverse flow was collapsed")
    local focused = Observatory.migration_routes(world, 2, 1)
    check(#focused == 2 and focused[1].from_region == 1 and focused[2].to_region == 1,
        "regional filter omitted incoming or outgoing flow")
    local smaller = Observatory.migration_routes(world, 1, 9)
    check(#smaller == 1 and smaller[1].from_region == 8,
        "visible limit applied before the regional filter")
    check(#Observatory.migration_routes(world, 2, 7) == 0, "disconnected region inherited another route")
end)

test("mutations form parent-child lineage nodes for the evolution tree", function()
    local world = EON.WorldGen.generate(9004)
    for _, species in ipairs(world.planet.biosphere.species) do species.mutation_rate = 1 end
    EON.Biosphere.step(world, EON.RNG.new(555))
    local event
    for index = 1, #world.planet.biosphere.mutation_log do
        local candidate = world.planet.biosphere.mutation_log[index]
        if candidate.kind == "mutation" then event = candidate end
    end
    check(event ~= nil, "forced mutations produced no event")
    check(event.parent_lineage_id ~= nil and event.lineage_id ~= nil, "mutation lineage references missing")
    check(event.lineage_id ~= event.parent_lineage_id, "mutation did not create a child lineage")
    local tree = Observatory.evolution_tree(world, event.species_id, 48)
    check(#tree >= 2 and tree[1].kind == "root", "evolution tree root missing")
    local found_mutation = false
    for index = 1, #tree do
        if tree[index].kind == "mutation" and tree[index].parent_lineage_id == event.parent_lineage_id then
            found_mutation = true
        end
    end
    check(found_mutation, "evolution tree mutation node missing")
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
        species.adaptation_count = nil
        species.speciation_count = nil
        species.speciation_cooldown = nil
        species.competition_index = nil
        species.founder_traits = nil
        species.traits.moisture_optimum = nil
    end
    world.planet.biosphere.speciation_log = nil
    world.planet.biosphere.species_sequence = nil
    world.planet.biosphere.initial_species_count = nil
    world.planet.biosphere.peak_living_species = nil
    world.planet.biosphere.recovery_state = nil

    local migrated, reason = EON.Save.migrate(world)
    check(migrated ~= nil, "schema 2 additive migration failed: " .. tostring(reason))
    check(migrated.meta.schema_version == 2, "schema version changed unexpectedly")
    check(migrated.planet.biosphere.year == 37, "biosphere year was not synchronized")
    check(migrated.planet.biosphere.species_sequence == 8, "species sequence was not backfilled")
    check(migrated.planet.biosphere.initial_species_count == 8, "initial species count was not backfilled")
    check(migrated.planet.biosphere.speciation_log ~= nil, "speciation history was not backfilled")
    check(migrated.planet.biosphere.recovery_state and not migrated.planet.biosphere.recovery_state.active,
        "ecosystem recovery state was not backfilled")
    check(migrated.planet.biosphere.statistics_history[1].year == 37, "initial history year mismatch")
    for _, species in ipairs(migrated.planet.biosphere.species) do
        check(near(species.total_population, expected[species.id]), "legacy population changed")
        check(species.lineage_id == species.id, "legacy root lineage not restored")
        check(#species.migration_in == 128 and #species.migration_out == 128, "migration arrays not backfilled")
        check(species.generation == 0 and species.mutation_count == 0, "lineage counters not backfilled")
        check(species.adaptation_count == 0 and species.speciation_count == 0, "evolution counters not backfilled")
        check(species.traits.moisture_optimum ~= nil and species.founder_traits ~= nil,
            "heritable climate traits not backfilled")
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

test("planet profile drives atmospheric warming and hydrology", function()
    local greenhouse = EON.WorldGen.generate(87123)
    local baseline = clone(greenhouse)
    greenhouse.planet.profile.atmosphere_density = 0.90
    greenhouse.planet.profile.greenhouse_strength = 0.80
    baseline.planet.profile.atmosphere_density = 0.45
    baseline.planet.profile.greenhouse_strength = 0.20
    greenhouse.planet.climate.warming_offset = 0.10
    baseline.planet.climate.warming_offset = 0.10
    greenhouse.planet.climate.moisture_offset = 0.10
    baseline.planet.climate.moisture_offset = 0.10
    EON.Climate.begin_year(greenhouse, 1)
    EON.Climate.begin_year(baseline, 1)
    check(greenhouse.planet.climate.global_temperature_anomaly >
        baseline.planet.climate.global_temperature_anomaly,
        "greenhouse forcing did not amplify warming")

    local wet, dry = clone(greenhouse), clone(greenhouse)
    wet.planet.profile.water_inventory = 0.70
    dry.planet.profile.water_inventory = 0.30
    EON.Climate.begin_year(wet, 7)
    EON.Climate.begin_year(dry, 7)
    check(wet.planet.map.regions[64].climate_mean_moisture > dry.planet.map.regions[64].climate_mean_moisture,
        "water inventory did not amplify the hydrologic anomaly")
end)

test("all ten biomes are reachable and seasons do not cause false biome changes", function()
    local world = EON.WorldGen.generate(731991)
    local cases = {
        { "ocean", 0.10, 0.50, 0.50 }, { "tundra", 0.60, 0.05, 0.50 },
        { "boreal_forest", 0.60, 0.30, 0.60 }, { "temperate_forest", 0.60, 0.50, 0.70 },
        { "rainforest", 0.60, 0.80, 0.97 }, { "grassland", 0.60, 0.50, 0.40 },
        { "savanna", 0.60, 0.78, 0.30 }, { "desert", 0.60, 0.50, 0.05 },
        { "wetland", 0.60, 0.45, 0.97 }, { "alpine", 0.96, 0.50, 0.50 }
    }
    for index, case in ipairs(cases) do
        local region = world.planet.map.regions[index]
        region.elevation, region.base_temperature, region.base_moisture = case[2], case[3], case[4]
        region.temperature, region.moisture = case[3], case[4]
        region.biome, region.biome_candidate, region.biome_candidate_years = case[1], case[1], 0
    end
    world.planet.climate.warming_offset = 0
    world.planet.climate.moisture_offset = 0
    for year = 1, 4 do
        EON.Climate.begin_year(world, year)
        for season = 1, 4 do EON.Climate.apply_season(world, season) end
    end
    for index, case in ipairs(cases) do
        local region = world.planet.map.regions[index]
        check(region.biome == case[1], "expected reachable biome " .. case[1] .. ", got " .. tostring(region.biome))
        check(region.temperature >= 0 and region.temperature <= 1 and
            region.moisture >= 0 and region.moisture <= 1, "seasonal climate escaped [0,1]")
    end
    for _, change in ipairs(world.planet.climate.biome_change_log or {}) do
        check(change.region_id > #cases,
            "seasonal variation caused an unsupported transition in a controlled region")
    end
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


test("climate adaptation is heritable and creates a new evolutionary species", function()
    local world = EON.WorldGen.generate(8101)
    world.meta.year = 5
    world.planet.biosphere.year = 5
    local parent = world.planet.biosphere.species[1]
    local region = world.planet.map.regions[1]
    region.biome = "rainforest"
    region.temperature, region.moisture = 0.95, 0.90
    region.climate_mean_temperature, region.climate_mean_moisture = 0.95, 0.90
    region.base_temperature, region.base_moisture = 0.95, 0.90
    parent.traits.thermal_optimum = 0.20
    parent.traits.moisture_optimum = 0.20
    parent.founder_traits = { thermal_optimum = 0.20, moisture_optimum = 0.20 }
    for index = 1, #parent.populations do parent.populations[index] = 0 end
    parent.populations[1] = 100
    parent.extinct = false
    EON.Biosphere.recalculate(world.planet.map, world.planet.biosphere)

    check(EON.Biosphere.adapt_to_climate(world, 6), "climate adaptation API failed")
    check(parent.traits.thermal_optimum > 0.20, "thermal optimum did not adapt to occupied climate")
    check(parent.traits.moisture_optimum > 0.20, "moisture optimum did not adapt to occupied climate")
    check(parent.adaptation_count >= 2, "heritable adaptation events were not counted")

    local before_population = world.planet.biosphere.total_population
    local child, event = EON.Biosphere.speciate(world, parent.id, { 1 }, "тест климатической изоляции")
    check(child ~= nil, "speciation failed: " .. tostring(event))
    check(child.id ~= parent.id and child.parent_species_id == parent.id, "child species ancestry missing")
    check(child.lineage_id ~= parent.lineage_id, "child lineage was not split")
    check(child.traits.thermal_optimum > parent.traits.thermal_optimum, "child did not inherit niche adaptation")
    check(near(child.founder_traits.thermal_optimum, child.traits.thermal_optimum), "child founder traits are not inherited")
    check(child.populations[1] > 0 and parent.populations[1] < 100, "isolated population was not split")
    check(near(world.planet.biosphere.total_population, before_population), "speciation did not conserve population")
    check(#Observatory.latest_speciations(world, 4) == 1, "speciation event missing from observatory")
    local tree = Observatory.evolution_tree(world, child.id, 24)
    check(#tree >= 2 and tree[1].kind == "root", "child lineage tree root missing")
    check(tree[#tree].kind == "speciation", "speciation node missing from evolution tree")
end)

test("shared-resource and shared-diet competition reduce population growth", function()
    local competing = EON.WorldGen.generate(8102)
    local isolated = EON.WorldGen.generate(8102)
    local function prepare(world, has_competitor)
        local biosphere = world.planet.biosphere
        for index = 1, #biosphere.species do
            local species = biosphere.species[index]
            species.extinct = true
            for region_index = 1, #species.populations do species.populations[region_index] = 0 end
        end
        local producer_a, producer_b = biosphere.species[1], biosphere.species[2]
        producer_a.extinct = false
        producer_a.populations[1] = 10
        if has_competitor then
            producer_b.extinct = false
            producer_b.populations[1] = 20
        end
        local region = world.planet.map.regions[1]
        region.biome = "rainforest"
        region.base_temperature, region.base_moisture = 0.66, 0.84
        region.climate_mean_temperature, region.climate_mean_moisture = 0.66, 0.84
        region.temperature, region.moisture = 0.66, 0.84
        EON.Biosphere.recalculate(world.planet.map, biosphere)
    end
    prepare(competing, true)
    prepare(isolated, false)
    local rng_a, rng_b = EON.RNG.new(81021), EON.RNG.new(81021)
    EON.Biosphere.season_step(competing, rng_a)
    EON.Biosphere.season_step(isolated, rng_b)
    local pressure = EON.Biosphere.competition_pressure(
        competing.planet.map, competing.planet.biosphere, "cyanobacteria", 1)
    check(pressure > 0, "shared producer niche did not generate competition pressure")
    check(competing.planet.biosphere.species[1].populations[1] <
        isolated.planet.biosphere.species[1].populations[1],
        "competition did not reduce producer growth")
    local values = Observatory.layer_values(competing, "competition")
    check(values[1] > 0, "competition layer did not expose regional pressure")

    local consumers = EON.WorldGen.generate(81022)
    local consumers_isolated = EON.WorldGen.generate(81022)
    local function prepare_consumers(world, with_competitor)
        local species = world.planet.biosphere.species
        for index = 1, #species do
            species[index].extinct = true
            for region_index = 1, #species[index].populations do species[index].populations[region_index] = 0 end
        end
        species[1].extinct, species[1].populations[1] = false, 20
        species[2].extinct, species[2].populations[1] = false, 10
        species[3].extinct, species[3].populations[1] = false, 10
        if with_competitor then
            species[4].extinct, species[4].populations[1] = false, 20
        end
        local region = world.planet.map.regions[1]
        region.biome = "grassland"
        region.base_temperature, region.base_moisture = 0.58, 0.48
        region.climate_mean_temperature, region.climate_mean_moisture = 0.58, 0.48
        EON.Biosphere.recalculate(world.planet.map, world.planet.biosphere)
    end
    prepare_consumers(consumers, true)
    prepare_consumers(consumers_isolated, false)
    EON.Biosphere.season_step(consumers, EON.RNG.new(81023))
    EON.Biosphere.season_step(consumers_isolated, EON.RNG.new(81023))
    local diet_pressure = EON.Biosphere.competition_pressure(
        consumers.planet.map, consumers.planet.biosphere, "grazer", 1)
    check(diet_pressure > 0, "shared prey niche did not generate competition pressure")
    check(consumers.planet.biosphere.species[3].populations[1] <
        consumers_isolated.planet.biosphere.species[3].populations[1],
        "shared-diet competition did not reduce consumer growth")
end)


test("sustained climate divergence automatically produces a new species", function()
    local world = EON.WorldGen.generate(8105)
    local biosphere = world.planet.biosphere
    for index = 1, #biosphere.species do
        local species = biosphere.species[index]
        species.extinct = true
        for region_index = 1, #species.populations do species.populations[region_index] = 0 end
    end
    local parent = biosphere.species[1]
    parent.extinct = false
    parent.mutation_rate = 0
    parent.adaptation_count = 5
    parent.speciation_cooldown = 0
    parent.traits.thermal_optimum, parent.traits.moisture_optimum = 0.70, 0.70
    parent.founder_traits = { thermal_optimum = 0.05, moisture_optimum = 0.05 }
    parent.populations[1] = 100
    local region = world.planet.map.regions[1]
    region.biome = "rainforest"
    region.base_temperature, region.base_moisture = 0.95, 0.90
    region.climate_mean_temperature, region.climate_mean_moisture = 0.95, 0.90
    region.fertility, region.base_fertility, region.capacity = 1, 1, 100
    EON.Biosphere.recalculate(world.planet.map, biosphere)

    EON.Biosphere.step(world, EON.RNG.new(1))
    check(#biosphere.species == 9,
        "automatic climate-driven speciation did not add a species; parent_population=" ..
        tostring(parent.total_population) .. "; adaptations=" .. tostring(parent.adaptation_count) ..
        "; divergence=" .. tostring(math.abs(parent.traits.thermal_optimum - parent.founder_traits.thermal_optimum) +
            math.abs(parent.traits.moisture_optimum - parent.founder_traits.moisture_optimum)))
    check(#biosphere.speciation_log == 1, "automatic speciation event was not recorded")
    check(biosphere.species[9].parent_species_id == parent.id, "automatically emerged species has wrong parent")
    check(biosphere.species[9].total_population > 0, "new species has no transferred population")
end)


test("viable remnant consumer populations can recover below the competition threshold", function()
    local world = EON.WorldGen.generate(8201)
    local biosphere = world.planet.biosphere
    for index = 1, #biosphere.species do
        local species = biosphere.species[index]
        species.extinct = true
        for region_index = 1, #species.populations do species.populations[region_index] = 0 end
    end
    local producer = biosphere.species[1]
    local grazer = biosphere.species[3]
    producer.extinct, producer.populations[1] = false, 20
    grazer.extinct, grazer.populations[1] = false, 0.03
    local region = world.planet.map.regions[1]
    region.biome = "grassland"
    region.base_temperature, region.base_moisture = 0.58, 0.48
    region.climate_mean_temperature, region.climate_mean_moisture = 0.58, 0.48
    EON.Biosphere.recalculate(world.planet.map, biosphere)
    check(not grazer.extinct and grazer.total_population > 0.01, "remnant population was already extinct")

    EON.Biosphere.season_step(world, EON.RNG.new(82011))
    check(grazer.populations[1] > 0.03, "viable remnant population did not resume growth")
end)

test("mass extinction starts recovery and accelerates producer recolonization", function()
    local recovering = EON.WorldGen.generate(8103)
    local baseline = EON.WorldGen.generate(8103)
    local function prepare(world)
        world.meta.year = 10
        world.planet.biosphere.year = 10
        local species = world.planet.biosphere.species
        for index = 1, #species do
            species[index].extinct = true
            for region_index = 1, #species[index].populations do species[index].populations[region_index] = 0 end
        end
        species[1].extinct = false
        species[1].populations[2] = 8
        species[2].extinct = false
        species[2].populations[2] = 7
        local pioneer_region = world.planet.map.regions[2]
        pioneer_region.biome = "rainforest"
        pioneer_region.base_temperature, pioneer_region.base_moisture = 0.66, 0.84
        pioneer_region.climate_mean_temperature, pioneer_region.climate_mean_moisture = 0.66, 0.84
        species[3].extinct = false
        species[3].populations[1] = 0.012
        species[4].extinct = false
        species[4].populations[1] = 0.012
        world.planet.map.regions[1].biome = "grassland"
        EON.Biosphere.recalculate(world.planet.map, world.planet.biosphere)
    end
    prepare(recovering)
    prepare(baseline)
    local event_a = EON.Disasters.trigger(recovering, "wildfire", { 1 }, 1)
    local event_b = EON.Disasters.trigger(baseline, "wildfire", { 1 }, 1)
    check(event_a and event_b and #event_a.extinctions >= 2, "catastrophe did not cause a mass extinction")
    local state = recovering.planet.biosphere.recovery_state
    check(state.active and state.intensity > 0, "mass extinction did not activate recovery")
    check(state.crisis_count == 1 and state.events[1].extinct_species >= 2, "recovery crisis was not documented")

    baseline.planet.biosphere.recovery_state.active = false
    baseline.planet.biosphere.recovery_state.intensity = 0
    local rng_a, rng_b = EON.RNG.new(81031), EON.RNG.new(81031)
    EON.Biosphere.season_step(recovering, rng_a)
    EON.Biosphere.season_step(baseline, rng_b)
    check(recovering.planet.biosphere.species[1].populations[2] >
        baseline.planet.biosphere.species[1].populations[2],
        "recovery did not accelerate pioneer producer growth")
    for index = 1, 3 do
        EON.Biosphere.season_step(recovering, rng_a)
        EON.Biosphere.season_step(baseline, rng_b)
    end
    check(recovering.planet.biosphere.recovery_state.progress > 0, "ecosystem recovery progress was not measured")
    check(recovering.planet.ecology.recovery == recovering.planet.biosphere.recovery_state.progress,
        "recovery projection was not synchronized")
end)

test("speciation, adaptation and recovery remain deterministic across identical worlds", function()
    local left, right = EON.WorldGen.generate(8104), EON.WorldGen.generate(8104)
    for _, world in ipairs({ left, right }) do
        local parent = world.planet.biosphere.species[1]
        local region = world.planet.map.regions[1]
        region.biome = "rainforest"
        region.temperature, region.moisture = 0.95, 0.90
        region.climate_mean_temperature, region.climate_mean_moisture = 0.95, 0.90
        parent.traits.thermal_optimum, parent.traits.moisture_optimum = 0.25, 0.25
        for index = 1, #parent.populations do parent.populations[index] = 0 end
        parent.populations[1] = 80
        EON.Biosphere.recalculate(world.planet.map, world.planet.biosphere)
        EON.Biosphere.adapt_to_climate(world, 1)
        local child, reason = EON.Biosphere.speciate(world, parent.id, { 1 }, "детерминированный тест")
        check(child ~= nil, "deterministic speciation failed: " .. tostring(reason))
    end
    local a = left.planet.biosphere.species[#left.planet.biosphere.species]
    local b = right.planet.biosphere.species[#right.planet.biosphere.species]
    check(a.id == b.id and a.lineage_id == b.lineage_id, "species lineage IDs diverged")
    check(near(a.traits.thermal_optimum, b.traits.thermal_optimum), "inherited thermal adaptation diverged")
    check(near(a.total_population, b.total_population), "speciated population diverged")
end)


test("schema 2 round trip preserves new species lineages and active recovery", function()
    local world = EON.WorldGen.generate(8106)
    world.meta.year = 4
    world.planet.biosphere.year = 4
    local parent = world.planet.biosphere.species[1]
    for index = 1, #parent.populations do parent.populations[index] = 0 end
    parent.populations[1] = 80
    parent.extinct = false
    local region = world.planet.map.regions[1]
    region.biome = "rainforest"
    region.temperature, region.moisture = 0.94, 0.88
    region.climate_mean_temperature, region.climate_mean_moisture = 0.94, 0.88
    EON.Biosphere.recalculate(world.planet.map, world.planet.biosphere)
    local child, reason = EON.Biosphere.speciate(world, parent.id, { 1 }, "save compatibility")
    check(child ~= nil, "could not create species for save test: " .. tostring(reason))
    EON.Biosphere.begin_recovery(world, "save compatibility crisis", 0.65, 2)
    local child_id = child.id
    local population = world.planet.biosphere.total_population

    local migrated, migration_reason = EON.Save.migrate(world)
    check(migrated ~= nil, "schema 2 dynamic save migration failed: " .. tostring(migration_reason))
    check(migrated.meta.schema_version == 2, "dynamic save migration changed schema")
    check(migrated.planet.biosphere.species_sequence >= 9, "dynamic species sequence was lost")
    check(migrated.planet.biosphere.speciation_log[1].child_species_id == child_id, "species ancestry log was lost")
    check(migrated.planet.biosphere.recovery_state.active, "active ecosystem recovery was lost")
    check(migrated.planet.ecology.recovery_active == true, "recovery projection was not restored")
    check(near(migrated.planet.biosphere.total_population, population), "dynamic save migration changed population")
end)


test("food web rewires to living descendant prey without trophic cycles", function()
    local w = EON.WorldGen.generate(9101)
    local b = w.planet.biosphere
    local parent, grazer = b.species[1], b.species[3]
    parent.populations[1], grazer.populations[1] = 80, 40
    EON.Biosphere.recalculate(w.planet.map, b)
    local child = EON.Biosphere.speciate(w, parent.id, {1}, "test")
    check(child ~= nil, "child missing")
    parent.extinct = true
    EON.Biosphere.recalculate(w.planet.map, b)
    EON.Ecology.refresh_diets(w, 1)
    local by_id, found = {}, false
    for _, s in ipairs(b.species) do by_id[s.id] = s end
    for _, s in ipairs(b.species) do
        if not s.extinct then
            for _, id in ipairs(s.diet) do
                check(not by_id[id].extinct and by_id[id].trophic_level < s.trophic_level, "invalid dynamic edge")
                if s == grazer and id == child.id then found = true end
            end
        end
    end
    check(found and b.interactions.diet_changes > 0, "descendant not recruited as prey")
end)

test("predator and prey coevolve with inherited attack and defense", function()
    local w = EON.WorldGen.generate(9102)
    local b = w.planet.biosphere
    local predator, prey = b.species[6], b.species[3]
    predator.populations[1], prey.populations[1] = 100, 100
    EON.Biosphere.recalculate(w.planet.map, b)
    local old_attack, old_defense = predator.traits.attack, prey.traits.defense
    EON.Ecology.coevolve(w, 1)
    check(predator.traits.attack > old_attack and prey.traits.defense > old_defense, "reciprocal selection absent")
    local capture = EON.Ecology.capture(predator, prey)
    prey.traits.defense = 1
    check(EON.Ecology.capture(predator, prey) < capture, "defense has no effect on capture")
    local child = EON.Biosphere.speciate(w, prey.id, {1}, "test")
    check(child and near(child.traits.defense, prey.traits.defense), "defense not inherited")
    check(child.infection[1] == 0 and child.parasites[1] == 0, "new species shares infection state")
end)

test("symbiosis is reciprocal and niche crowding favors adapted species", function()
    local w = EON.WorldGen.generate(9103)
    local b, r = w.planet.biosphere, w.planet.map.regions[1]
    for _, s in ipairs(b.species) do
        for i = 1, #s.populations do s.populations[i] = 0 end
    end
    local a, c = b.species[1], b.species[2]
    a.traits.thermal_optimum, c.traits.thermal_optimum = 0.1, 0.9
    a.populations[1], c.populations[1] = 8, 8
    r.capacity, r.biome = 100, "rainforest"
    EON.Ecology.season(w, 1)
    check(a.populations[1] > 8 and c.populations[1] > 8 and r.symbiosis > 0, "mutual benefit missing")
    a.traits.thermal_optimum = c.traits.thermal_optimum
    a.traits.moisture_optimum = c.traits.moisture_optimum
    a.habitats.rainforest, c.habitats.rainforest = 1, 0.1
    a.populations[1], c.populations[1] = 90, 90
    EON.Ecology.season(w, 1)
    check(r.niche_pressure > 0 and a.populations[1] > c.populations[1] and c.populations[1] < 90, "niche displacement missing")
end)

test("fictional disease spreads regionally, immunity protects and parasite burden depends on hosts", function()
    local w = EON.WorldGen.generate(9104)
    local b, map = w.planet.biosphere, w.planet.map
    local a, c = b.species[3], b.species[4]
    local r, next_r = 1, map.regions[1].neighbors[1]
    for _, s in ipairs(b.species) do for i = 1, #s.populations do s.populations[i] = 0 end end
    a.populations[r], c.populations[r], a.populations[next_r] = 25, 25, 10
    a.traits.immunity, c.traits.immunity = 0, 1
    a.infection[r], c.infection[r] = 0.6, 0.6
    EON.Ecology.season(w, 1)
    check(a.infection[next_r] > 0, "neighbor transmission absent")
    check(c.infection[r] < a.infection[r] and c.parasites[r] < a.parasites[r], "immunity has no effect")
    check(map.regions[r].disease_pressure > 0 and a.parasites[r] > 0, "health pressures missing")
    a.populations[r] = 0
    EON.Ecology.season(w, 1)
    check(a.infection[r] == 0 and a.parasites[r] == 0 and a.populations[r] == 0, "hostless burden or resurrection")
    local values = Observatory.layer_values(w, "disease")
    check(#values == 128, "disease map absent")
end)

test("coevolution schema 2 backfill and continuation preserve health and inherited traits", function()
    local a, b = EON.WorldGen.generate(9105), EON.WorldGen.generate(9105)
    for _, w in ipairs({a,b}) do
        local bio = w.planet.biosphere
        bio.interactions = nil
        for _, s in ipairs(bio.species) do
            s.infection, s.parasites = nil, nil
            s.traits.attack, s.traits.defense, s.traits.immunity = nil,nil,nil
        end
        check(EON.Save.migrate(w) ~= nil and w.meta.schema_version == 2, "schema backfill failed")
        bio.species[3].infection[1] = 0.3
        bio.species[3].traits.immunity = 0.8
    end
    EON.Save.migrate(b)
    check(b.planet.biosphere.species[3].infection[1] == 0.3, "infection lost during migration")
    local ra, rb = EON.RNG.new(91051), EON.RNG.new(91051)
    for i = 1, 8 do EON.Biosphere.season_step(a, ra); EON.Biosphere.season_step(b, rb) end
    local x, y = a.planet.biosphere, b.planet.biosphere
    check(#x.species == #y.species and x.interactions.diet_changes == y.interactions.diet_changes, "continuation diverged")
    for i = 1, #x.species do
        check(near(x.species[i].total_population, y.species[i].total_population), "population diverged")
        check(near(x.species[i].traits.immunity, y.species[i].traits.immunity), "trait diverged")
    end
end)


local function civilization_fixture(seed)
    local w=EON.WorldGen.generate(seed)
    local b=w.planet.biosphere
    local s=b.species[3]
    local r=w.planet.map.regions[1]
    r.biome="grassland"; r.fertility=.8; r.capacity=86; r.disturbance=0
    s.extinct=false; s.populations[1]=8
    b.species[1].populations[1]=60
    EON.Biosphere.recalculate(w.planet.map,b)
    return w,s,r
end

test("ocean and steppe societies unlock different subsistence and reduce harvest in adapted biomes",function()
    local function advance(biome,species_index,use_specialization)
        local world=EON.WorldGen.generate(9299)
        local biosphere=world.planet.biosphere
        local species=biosphere.species[species_index]
        local region=world.planet.map.regions[1]
        region.biome,region.disturbance,region.moisture=biome,0,.35
        species.populations[1]=8
        biosphere.species[1].populations[1]=60
        local society=assert(EON.Civilization.found(world,species.id,1,1))
        local town=world.civilization.settlements[1]
        if not use_specialization then society.subsistence=nil end
        society.tech_level,society.knowledge=1,6
        society.technologies={"tools"}
        town.materials=2
        EON.Civilization.step(world,1)
        check(society.tech_level==2,"early development did not progress")
        EON.Civilization.step(world,2)
        return society,town,world
    end
    for _,case in ipairs({
        {"ocean",5,"aquatic","managed_filtration"},
        {"grassland",3,"pastoral","seasonal_ranges"}
    }) do
        local society,town,world=advance(case[1],case[2],true)
        local previous,previous_town=advance(case[1],case[2],false)
        check(society.subsistence==case[3] and society.technologies[2]==case[4],"wrong specialization")
        check(previous.subsistence==nil and previous.technologies[2]=="agriculture","legacy technology changed")
        check(town.harvest<previous_town.harvest and near(town.food_security,previous_town.food_security),
            "the invention should feed the same population with less harvest in its own habitat")
        check(EON.Save.migrate(world) and society.subsistence==case[3]
            and society.technologies[2]==case[4],"migration lost specialization")
    end
end)

test("founder-site diagnostic separates missing habitat from unavailable settlements",function()
    local w,s,r=civilization_fixture(9201)
    local C=EON.Civilization
    local bio=w.planet.biosphere
    for i in ipairs(w.planet.map.regions) do
        s.populations[i]=0
        for _,species in ipairs(bio.species) do
            if species.role=="producer" then species.populations[i]=0 end
        end
    end
    local function expect(site,density,habitat,food,viable,free)
        local _,place,_,_,_,f=C.founding_diagnostic(w,s.id,true)
        check(place==site and f.density==density and f.habitat==habitat and
            f.food==food and f.viable==viable and f.free==free,"incorrect founding-site funnel")
    end
    expect(nil,0,0,0,0,0)
    s.populations[1]=5
    s.habitats[r.biome]=.2
    expect(nil,1,0,0,0,0)
    s.habitats[r.biome]=.4
    expect(nil,1,1,0,0,0)
    bio.species[1].populations[1]=10
    r.disturbance=1
    expect(nil,1,1,1,0,0)
    r.disturbance=0
    w.civilization.settlements[1]={region_id=1,population=8}
    expect(nil,1,1,1,1,0)
    w.civilization.settlements[1]=nil
    expect(1,1,1,1,1,1)
    local _,regular,_,_,_,detail=C.founding_diagnostic(w,s.id)
    check(regular==1 and detail==nil and s.populations[1]==5,"probe modified game state")
end)

test("sapience emerges autonomously from a viable wild population",function()
    local w,s,r=civilization_fixture(9201)
    local c=w.civilization
    for _, key in ipairs({"communication", "memory", "learning", "sociality", "manipulation", "senses"}) do
        s.traits[key]=.9
    end
    for biome in pairs(s.habitats) do s.habitats[biome]=1 end
    s.populations[1]=20
    EON.Biosphere.recalculate(w.planet.map,w.planet.biosphere)
    local before=s.populations[1]
    local body,site,gate,p,threshold=EON.Civilization.founding_diagnostic(w,s.id)
    check(body.cognitive_ready and body.eligible and site==1 and gate=="time" and p==0 and threshold>0,
        "founding diagnostic did not isolate the progression gate")
    check(s.populations[1]==before and #c.societies==0 and c.candidates[s.id]==nil,
        "founding diagnostic changed the simulation")
    c.candidates[s.id]=2
    local _,_,qualified=EON.Civilization.founding_diagnostic(w,s.id)
    check(qualified=="qualified","founding diagnostic did not identify a viable society")
    check(EON.Civilization.step(w,50),"annual civilization step failed")
    check(#c.societies==1 and #c.settlements==1,"no autonomous emergence")
    local v=c.societies[1]
    local settlement=c.settlements[1]
    check(v.species_id==s.id and s.sapient,"ancestry missing")
    check(settlement.population>=20 and settlement.population<=60,"invalid founders")
    local site=settlement.region_id
    check(site==1,"unexpected founding site")
    check(near(s.populations[site]+settlement.population/100,before),"founders created from nothing")
    check(c.events[1].kind=="founding","founding missing")
    check(not EON.Civilization.step(w,50),"duplicate annual update")
end)

test("diplomacy presents current living pairs and their real events",function()
    local w=EON.WorldGen.generate(3874973)
    w.meta.year=160
    w.civilization={
        societies={{id="d",population=50,extinct=true},{id="b",population=35},{id="a",population=60}},
        settlements={
            {civilization_id="a",population=30,region_id=9},
            {civilization_id="a",population=30,region_id=8},
            {civilization_id="b",population=35,region_id=1},
            {civilization_id="b",population=0,region_id=4},
            {civilization_id="d",population=50,region_id=12},
        },
        politics={
            relations={
                ["a|b"]={a_id="b",b_id="a",treaty="peace",last_trade_year=157},
                ["b|d"]={a_id="b",b_id="d",treaty="war"},
            },
            events={
                {a_id="a",b_id="b",year=150,kind="war"},
                {a_id="b",b_id="a",year=159,kind="peace"},
                {a_id="b",b_id="a",year=161,kind="war"},
                {a_id="b",b_id="",year=160,kind="government"},
            },
        },
    }
    local pairs=Observatory.diplomacy_pairs(w)
    check(#pairs==1 and pairs[1].a.id=="a" and pairs[1].b.id=="b")
    check(pairs[1].home_a.region_id==8 and pairs[1].home_b.region_id==1)
    check(pairs[1].treaty=="peace" and pairs[1].event.year==159 and pairs[1].trade_year==157)
    check(w.civilization.politics.relations["a|b"].a_id=="b","view reordered simulation data")
    w.civilization.settlements[3].population=0
    check(#Observatory.diplomacy_pairs(w)==0,"abandoned settlement shown")
end)

test("civilization globe retains only recent living trade links",function()
    local w={meta={year=100},civilization={settlements={
        {id="a",region_id=18,population=20}, {id="b",region_id=1,population=15},
        {id="c",region_id=2,population=15}, {id="old",region_id=3,population=0},
        {id="d",region_id=4,population=15}
    },politics={trade_routes={
        {year=95,from="c",to="d"}, {year=96,from="b",to="c"},
        {year=98,from="b",to="a"}, {year=99,from="a",to="b"},
        {year=100,from="a",to="old"}, {year=100,from="a",to="missing"},
        {year=101,from="a",to="d"}
    }}}}
    local links=Observatory.recent_trade_links(w)
    check(#links==2 and links[1].first==1 and links[1].last==18 and links[1].year==99,
        "newest undirected trade link not selected")
    check(links[2].first==1 and links[2].last==2 and links[2].year==96,
        "fifth year was not included or an invalid link was selected")
    check(#Observatory.recent_trade_links(w,1)==1 and #w.civilization.politics.trade_routes==7,
        "link limit or observational ledger contract violated")
    w.meta.year=106
    check(#Observatory.recent_trade_links(w)==0,"stale trade still painted on globe")
end)

test("civilization consumes resources, grows, innovates and changes climate",function()
    local w,s,r=civilization_fixture(9202)
    local v=EON.Civilization.found(w,s.id,1,1)
    check(v~=nil,"founding failed")
    local c=w.civilization
    local a=c.settlements[1]
    local p,minerals,biomass=a.population,r.minerals,w.planet.biosphere.species[1].populations[1]
    v.knowledge=2; a.materials=1
    EON.Civilization.step(w,1)
    check(a.population>p and a.births>a.deaths,"demography failed")
    check(r.minerals<minerals and a.mined>0,"minerals not extracted")
    check(w.planet.biosphere.species[1].populations[1]<biomass and a.harvest>0,"harvest not removed")
    check(v.tech_level==1 and v.technologies[1]=="tools","technology not unlocked")
    check(r.pollution>0 and w.planet.climate.civilization_warming>0,"environment impact missing")
    check(v.culture.curiosity>0 and v.culture.curiosity<=1,"culture invalid")
    local summary=Observatory.civilization_summary(w,1)
    check(summary.settlement==a and summary.society==v,"settlement projection failed")
end)

test("settlement expansion transfers population and consumes materials",function()
    local w,s,r=civilization_fixture(9203)
    local v=EON.Civilization.found(w,s.id,1,1)
    local c=w.civilization
    local a=c.settlements[1]
    a.population=150; a.food=10; a.materials=3
    v.tech_level=1; v.technologies={"tools"}
    local next_id=r.neighbors[1]
    local next_r=w.planet.map.regions[next_id]
    next_r.biome="grassland"; next_r.disturbance=0
    w.planet.biosphere.species[1].populations[next_id]=60
    EON.Civilization.step(w,1)
    check(#c.settlements==2,"expansion missing")
    local child=c.settlements[2]
    check(child.region_id~=1 and child.population>0,"invalid colony")
    check(near(a.population+child.population,150+a.births-a.deaths),"expansion duplicated population")
    check(near(c.population,a.population+child.population),"aggregate population mismatch")
end)

test("resource starvation can destroy a civilization without resurrecting it",function()
    local w,s,r=civilization_fixture(9204)
    local v=EON.Civilization.found(w,s.id,1,1)
    local c=w.civilization
    local a=c.settlements[1]
    for _,sp in ipairs(w.planet.biosphere.species) do
        if sp.role=="producer" then sp.populations[1]=0 end
    end
    a.population=1.1; a.food=0
    r.disturbance=1
    EON.Civilization.step(w,1)
    check(a.food_security==0 and a.population==0 and v.extinct,"collapse missing")
    check(c.population==0 and c.living_societies==0,"extinct population counted")
    check(Observatory.civilization_empty(w)=="historical","collapse cannot erase evidence of established society")
    check(c.events[#c.events].kind=="collapse","collapse not recorded")
    local revived=EON.Civilization.found(w,s.id,1,2)
    check(revived==nil,"extinct civilization resurrected")
end)

test("empty civilization views distinguish biosphere, legacy data and past societies",function()
    local w={civilization={},planet={biosphere={species={{total_population=.15}}}}}
    check(Observatory.civilization_empty(w)=="biosphere","fractional life must be visible")
    w.civilization.legacy_population=5
    check(Observatory.civilization_empty(w)=="legacy","legacy population is not proof of settlement presence")
    w.civilization.societies={{population=0,extinct=true}}
    check(Observatory.civilization_empty(w)=="historical","past society disappears")
    w.civilization={};w.planet.biosphere.species[1].extinct=true
    w.planetary={had_civilization=true}
    check(Observatory.civilization_empty(w)=="historical","retained past evidence must survive empty rosters")
    w.planetary.had_civilization=false
    check(Observatory.civilization_empty(w)=="unobserved","extinct species is not observed life")
end)

test("civilization state migrates idempotently and continues deterministically",function()
    local a,s=civilization_fixture(9205)
    local b,t=civilization_fixture(9205)
    for _,w in ipairs({a,b}) do
        local sp=w.planet.biosphere.species[3]
        EON.Civilization.found(w,sp.id,1,1)
        EON.Civilization.step(w,1)
    end
    local function copy(x)
        if type(x)~="table" then return x end
        local out={}
        for k,v in pairs(x) do out[k]=copy(v) end
        return out
    end
    b=copy(b)
    local stock=b.civilization.settlements[1].food
    check(EON.Save.migrate(b) and b.meta.schema_version==2,"schema migration failed")
    check(near(stock,b.civilization.settlements[1].food),"stock lost")
    for y=2,20 do EON.Civilization.step(a,y); EON.Civilization.step(b,y) end
    check(near(a.civilization.population,b.civilization.population),"population diverged")
    check(near(a.civilization.knowledge,b.civilization.knowledge),"knowledge diverged")
    check(near(a.planet.climate.civilization_warming,b.planet.climate.civilization_warming),"climate diverged")
    check(#a.civilization.events==#b.civilization.events,"event count diverged")
end)

test("legacy civilization aggregates survive schema 2 migration",function()
    local w=EON.WorldGen.generate(9206)
    w.civilization={population=1234,knowledge=17,era_name="Legacy",social={stability=.8}}
    local old_history={year=1,kind="legacy"}
    w.history={old_history}
    check(EON.Save.migrate(w)~=nil,"legacy migration failed")
    check(w.civilization.population==1234 and w.civilization.knowledge==17,"legacy aggregates lost")
    check(w.civilization.era_name=="Legacy" and w.civilization.social.stability==.8,"legacy culture lost")
    check(w.history[1]==old_history,"legacy history lost")
    check(EON.Save.migrate(w)~=nil and w.civilization.population==1234,"migration duplicated population")
end)

test("civilizations integrate with the biosphere annual cycle",function()
    local w,s,r=civilization_fixture(9207)
    local v=EON.Civilization.found(w,s.id,1,0)
    check(v~=nil,"founding failed")
    local rng=EON.RNG.new(w.rng_states.biosphere)
    for i=1,3 do EON.Biosphere.season_step(w,rng) end
    check(w.civilization.last_year==0,"civilization updated before year end")
    EON.Biosphere.season_step(w,rng)
    check(w.civilization.last_year==1 and w.civilization.settlements[1].harvest>0,"annual integration failed")
    local history=w.planet.biosphere.statistics_history
    check(near(history[#history].civilization_population,w.civilization.population),"history missing civilization population")
end)


local function two_civilizations(seed)
    local w=EON.WorldGen.generate(seed)
    local map,b=w.planet.map,w.planet.biosphere
    local first=1
    local second=map.regions[first].neighbors[1]
    for _,id in ipairs({first,second}) do
        local r=map.regions[id]
        r.biome="grassland"; r.fertility=.8; r.capacity=86; r.disturbance=0; r.pollution=0
        b.species[1].populations[id]=60
    end
    local a,beta=b.species[3],b.species[6]
    a.extinct,beta.extinct=false,false
    a.habitats.grassland,beta.habitats.grassland=1,1
    a.populations[first],beta.populations[second]=8,8
    EON.Biosphere.recalculate(map,b)
    EON.Civilization.initialize(w)
    EON.Politics.initialize(w)
    local v1=EON.Civilization.found(w,a.id,first,0)
    local v2=EON.Civilization.found(w,beta.id,second,0)
    check(v1 and v2,"two founding societies required")
    EON.Politics.initialize(w)
    return w,v1,v2,first,second
end
local Situations = require "scripts.situations"
local function food_case()
    local w,a,b,ra,rb=two_civilizations(9302)
    local from,to=unpack(w.civilization.settlements)
    from.food,to.food=1.5,.20
    local rel=EON.Politics.relation(w,a.id,b.id)
    rel.attitude=.4
    return w,from,to,rel,ra,rb
end

test("food shortage: open path and neutral relations allow 0.25 surplus",function()
    local w,from,to,rel=food_case()
    for i=1,2 do
        local r=Situations.food_shortage(w,to.id)
        check(#r.actions==1 and #r.rejected==0)
        local a=r.actions[1]
        check(a.kind=="send_food" and a.from==from.id and a.to==to.id)
        check(a.reason=="reachable_surplus" and a.amount==.25 and a.connected)
        check(a.stock==1.5 and a.target_stock==.20 and a.attitude==.4 and a.treaty=="neutral")
        check(from.food==1.5 and to.food==.20 and rel.attitude==.4)
        check(#w.civilization.politics.trade_routes==0)
    end
    to.food=.65
    check(#Situations.food_shortage(w,to.id).actions==0)
end)

test("food shortage: no direct path blocks delivery despite surplus",function()
    local w,from,to,rel,ra,rb=food_case()
    for _,id in ipairs({ra,rb}) do
        local neighbors=w.planet.map.regions[id].neighbors
        for i=#neighbors,1,-1 do
            if neighbors[i]==ra or neighbors[i]==rb then table.remove(neighbors,i) end
        end
    end
    local r=Situations.food_shortage(w,to.id)
    check(#r.actions==0 and #r.rejected==1)
    check(r.rejected[1].reason=="no_direct_path" and not r.rejected[1].connected)
end)

test("food shortage: reserve of 1.25 leaves no surplus",function()
    local w,from,to=food_case()
    from.food=1.25
    local r=Situations.food_shortage(w,to.id)
    check(#r.actions==0 and #r.rejected==1)
    check(r.rejected[1].reason=="no_surplus" and r.rejected[1].connected)
end)

test("food shortage: war and hostile attitude each block delivery",function()
    local w,from,to,rel=food_case()
    rel.treaty="war"
    local r=Situations.food_shortage(w,to.id)
    check(#r.actions==0 and r.rejected[1].reason=="war")
    rel.treaty,rel.attitude="neutral",-.55
    r=Situations.food_shortage(w,to.id)
    check(#r.actions==0 and r.rejected[1].reason=="hostile")
end)


test("political institutions evolve from tribal council to a city-state and republic",function()
    local w,source= civilization_fixture(9301)
    local v=EON.Civilization.found(w,source.id,1,1)
    check(v~=nil,"founding failed")
    local c=w.civilization
    v.tech_level=4; v.culture.cooperation=.8
    c.settlements[1].population=120
    c.settlements[2]={id="extra_1",civilization_id=v.id,region_id=2,population=10,food=1,materials=1}
    c.settlements[3]={id="extra_2",civilization_id=v.id,region_id=3,population=10,food=1,materials=1}
    EON.Politics.initialize(w)
    EON.Politics.step(w,1)
    check(v.government=="Городская республика","republic not established")
    check(v.legitimacy>=0 and v.legitimacy<=1 and v.treasury>0,"institutions lack legitimacy or treasury")
    check(EON.Politics.summary(w,v.id).government==v.government,"political summary mismatch")
end)

test("adjacent settlements exchange surplus food and minerals through trade routes",function()
    local w,a,b,ra,rb=two_civilizations(9302)
    local sa,sb=w.civilization.settlements[1],w.civilization.settlements[2]
    sa.food, sb.food=4,.01
    sa.materials,sb.materials=2,.01
    EON.Politics.step(w,1)
    check(sb.food>.01 and sa.food<4,"food trade did not transfer stocks")
    check(sb.materials>.01 and sa.materials<2,"material trade did not transfer stocks")
    check(#w.civilization.politics.trade_routes>0,"trade route not recorded")
    local rel=EON.Politics.relation(w,a.id,b.id)
    check(rel and rel.trade_volume>0 and rel.last_trade_year==1,"diplomatic trade not recorded")
end)

test("sustained trade and trust establish a diplomatic alliance",function()
    local w,a,b=two_civilizations(9303)
    local sa,sb=w.civilization.settlements[1],w.civilization.settlements[2]
    sa.food,sb.food=4,.01
    local rel=EON.Politics.relation(w,a.id,b.id)
    rel.attitude=.8
    rel.trust_years=4
    EON.Politics.step(w,1)
    check(rel.treaty=="alliance" and rel.trust_years==5,"alliance threshold not reached")
    check(w.civilization.politics.events[#w.civilization.politics.events].kind=="alliance","alliance event missing")
end)

test("resource-border tension can trigger war, attrition and eventual peace",function()
    local w,a,b=two_civilizations(9304)
    a.tech_level,b.tech_level=2,2
    a.population,b.population=100,100
    local sa,sb=w.civilization.settlements[1],w.civilization.settlements[2]
    sa.population,sb.population=100,100
    local rel=EON.Politics.relation(w,a.id,b.id)
    rel.tension=.95
    EON.Politics.step(w,1)
    check(rel.treaty=="war","war declaration missing")
    local before_a,before_b=sa.population,sb.population
    EON.Politics.step(w,2)
    check(sa.population<before_a and sb.population<before_b,"war attrition missing")
    for year=3,10 do EON.Politics.step(w,year) end
    check(rel.treaty=="peace" and rel.war_years>=5,"war did not reach peace settlement")
    local saw_war,saw_peace=false,false
    for _,e in ipairs(w.civilization.politics.events) do
        if e.kind=="war" then saw_war=true elseif e.kind=="peace" then saw_peace=true end
    end
    check(saw_war and saw_peace,"diplomatic history incomplete")
end)

test("political and diplomatic simulation is deterministic and schema 2 safe",function()
    local a,v1,v2=two_civilizations(9305)
    local b=EON.WorldGen.generate(9305)
    local map,bio=b.planet.map,b.planet.biosphere
    local ra=map.regions[1].neighbors[1]
    for _,id in ipairs({1,ra}) do map.regions[id].biome="grassland"; bio.species[1].populations[id]=60 end
    bio.species[3].habitats.grassland,bio.species[6].habitats.grassland=1,1
    bio.species[3].populations[1],bio.species[6].populations[ra]=8,8
    EON.Biosphere.recalculate(map,bio)
    EON.Civilization.initialize(b)
    EON.Civilization.found(b,bio.species[3].id,1,0)
    EON.Civilization.found(b,bio.species[6].id,ra,0)
    EON.Politics.initialize(b)
    for year=1,12 do EON.Politics.step(a,year); EON.Politics.step(b,year) end
    check(near(a.civilization.societies[1].treasury,b.civilization.societies[1].treasury),"treasury diverged")
    check(a.civilization.politics.relations[v1.id.."|"..v2.id].treaty==
        b.civilization.politics.relations[v1.id.."|"..v2.id].treaty,"treaties diverged")
    check(EON.Save.migrate(a)~=nil and a.meta.schema_version==2,"schema migration failed")
    local routes=#a.civilization.politics.trade_routes
    check(EON.Save.migrate(a)~=nil and #a.civilization.politics.trade_routes==routes,"migration duplicated trade routes")
end)


test("creator offers actual disaster context, limited resources and one decision",function()
    local w=EON.WorldGen.generate(9401)
    local c=w.creator
    local region=w.planet.map.regions[1]
    region.disturbance=.9
    w.meta.year=6
    check(EON.Creator.step(w,6),"annual step failed")
    check(c.pending and c.pending.kind=="recovery" and c.pending.region_id==1,"disaster offer missing")
    local id=c.pending.id
    local before=region.disturbance
    local balance=c.influence
    local ok,reason=EON.Creator.choose(w,id,"restore")
    check(not ok and reason=="insufficient_influence" and c.influence==balance and c.pending.id==id,"unaffordable choice mutated state")
    c.influence=25
    check(not EON.Creator.choose(w,id+1,"restore"),"stale event accepted")
    check(not EON.Creator.choose(w,id,"inspire"),"wrong-context choice accepted")
    check(EON.Creator.choose(w,id,"restore"),"valid choice failed")
    check(c.influence==13 and c.pending==nil and #c.effects==1,"influence or effect incorrect")
    check(region.disturbance<before and c.effects[1].remaining==4,"immediate restoration missing")
    check(not EON.Creator.choose(w,id,"restore") and c.influence==13,"duplicate choice accepted")
end)

test("creator consequences survive save and finish exactly once",function()
    local w=EON.WorldGen.generate(9402)
    local c=w.creator
    w.planet.map.regions[1].disturbance=.9
    w.meta.year=6; EON.Creator.step(w,6)
    c.influence=42
    check(EON.Creator.choose(w,c.pending.id,"restore"),"restore failed")
    local previous_sys=_G.sys
    local storage={}
    local function clone(x)
        if type(x)~="table" then return x end
        local out={}
        for k,v in pairs(x) do out[k]=clone(v) end
        return out
    end
    _G.sys={save=function(slot,value) storage[slot]=clone(value); return true end,
        load=function(slot) return clone(storage[slot]) end}
    check(EON.Save.save(w,"creator"),"creator save failed")
    local loaded=EON.Save.load("creator")
    _G.sys=previous_sys
    check(loaded and loaded.meta.schema_version==2,"creator load failed")
    check(loaded.creator.influence==30 and #loaded.creator.effects==1,"effect lost")
    for year=7,10 do
        w.meta.year=year; loaded.meta.year=year
        EON.Creator.step(w,year); EON.Creator.step(loaded,year)
        local disturbance=loaded.planet.map.regions[1].disturbance
        check(not EON.Creator.step(loaded,year),"duplicate annual effect")
        check(near(disturbance,loaded.planet.map.regions[1].disturbance),"duplicate effect changed region")
    end
    check(#loaded.creator.effects==0 and #w.creator.effects==0,"effect never ended")
    check(near(w.planet.map.regions[1].disturbance,loaded.planet.map.regions[1].disturbance),"restoration diverged")
    check(loaded.creator.log[#loaded.creator.log].kind=="effect_complete","completion missing")
end)

test("creator scenery uses the real region or a scope-appropriate fallback",function()
    local Context=require "scripts.creator_scene_context"
    local w=EON.WorldGen.generate(1466206)
    w.civilization.settlements={
        {civilization_id="s",region_id=9,population=20},
        {civilization_id="s",region_id=7,population=20},
        {civilization_id="s",region_id=8,population=19},
        {civilization_id="other",region_id=2,population=200},
        {civilization_id="s",region_id=4,population=0},
    }
    local insight={kind="insight",society_id="s"}
    check(Context.region(w,insight)==nil)
    check(insight.region_id==nil)
    check(Context.region(w,{kind="war",society_id="s"})==nil)
    check(Context.region(w,{kind="insight",society_id="absent"})==nil)
    check(Context.region(w,{kind="recovery",region_id=8}).id==8)
    check(Context.region(w,{kind="insight",region_id=9,society_id="s"}).id==9)
    check(Context.region(w,{kind="war",region_id=999})==nil)
end)

test("unattended creator events expire without stopping world or spending influence",function()
    local w=EON.WorldGen.generate(9403)
    local c=w.creator
    w.planet.map.regions[1].disturbance=.9
    w.meta.year=6; EON.Creator.step(w,6)
    local id=c.pending.id
    w.meta.year=12; EON.Creator.step(w,12)
    check(c.pending==nil and c.log[#c.log].kind=="expired","offer did not expire")
    check(not EON.Creator.choose(w,id,"restore"),"expired offer accepted")
    check(c.influence>0,"expiry spent influence")
    w.meta.year=22; EON.Creator.step(w,22)
    check(c.pending and c.pending.id~=id,"new offer missing")
    local balance=c.influence
    check(EON.Creator.choose(w,c.pending.id,"observe") and c.influence==balance and #c.effects==0,"observing was not free")
    check(EON.Creator.set_level(w,"high") and not EON.Creator.set_level(w,"invalid"),"frequency validation failed")
    w.meta.year=38; EON.Creator.step(w,38)
    check(c.next_offer_year==46,"high cadence incorrect")
    c.influence=99.9; w.meta.year=39; EON.Creator.step(w,39)
    check(c.influence==100,"influence cap missing")
end)

test("creator can support a starving settlement without guaranteeing its survival",function()
    local w,source,r=civilization_fixture(9404)
    local v=EON.Civilization.found(w,source.id,1,0)
    check(v~=nil,"founding failed")
    local s=w.civilization.settlements[1]
    s.food_security=.05; s.food=0
    w.meta.year=6; EON.Creator.step(w,6)
    check(w.creator.pending.kind=="famine","famine context missing")
    w.creator.influence=30
    check(EON.Creator.choose(w,w.creator.pending.id,"relief"),"relief failed")
    check(s.food>0 and v.culture.reverence>0 and #w.creator.effects==1,"relief did not affect stocks and culture")
    s.population=0
    w.meta.year=7; EON.Creator.step(w,7)
    check(s.population==0 and #w.creator.effects==0 and w.creator.log[#w.creator.log].kind=="effect_lost","dead target revived or effect retained")
end)

test("creator mediates existing diplomatic tensions with bounded consequences",function()
    local w,a,b=two_civilizations(9405)
    local rel=EON.Politics.relation(w,a.id,b.id)
    rel.tension=.95; rel.treaty="war"
    w.meta.year=6; EON.Creator.step(w,6)
    check(w.creator.pending and w.creator.pending.kind=="war","war context missing")
    local before=rel.tension
    w.creator.influence=30
    check(EON.Creator.choose(w,w.creator.pending.id,"mediate"),"mediation failed")
    check(rel.tension<before and rel.attitude>0 and rel.treaty=="war","mediation ignored tension or forced peace")
end)

test("creator legacy fields and pending choice migrate without resetting state",function()
    local w=EON.WorldGen.generate(9406)
    w.creator={influence=42,intervention_level="low"}
    check(EON.Save.migrate(w) and w.creator.influence==42 and w.creator.intervention_level=="low","legacy creator reset")
    w.planet.map.regions[1].disturbance=.9
    w.meta.year=6; EON.Creator.step(w,6)
    local id=w.creator.pending.id
    check(EON.Save.migrate(w) and w.creator.pending.id==id and w.creator.next_offer_year==34,"pending offer changed on migration")
    local options=EON.Creator.options(w)
    check(#options==3 and options[3].cost==0,"options missing")
    options[1].cost=0
    check(EON.Creator.options(w)[1].cost==12,"option definitions mutable")
end)

test("creator integrates into yearly simulation without automatic intervention",function()
    local w=EON.WorldGen.generate(9407)
    local rng=EON.RNG.new(w.rng_states.biosphere)
    for i=1,3 do EON.Biosphere.season_step(w,rng) end
    check(w.creator.last_year==0 and w.creator.influence==0,"creator accrued within season")
    EON.Biosphere.season_step(w,rng)
    check(w.creator.last_year==1 and w.creator.influence>.0 and #w.creator.effects==0,"annual creator integration missing")
end)


test("creator biological choices alter infection and inherited adaptation with tradeoffs",function()
    local w=EON.WorldGen.generate(9408)
    local sp=w.planet.biosphere.species[3]
    sp.extinct=false
    sp.populations[1]=5
    sp.infection[1]=.8
    sp.parasites[1]=.2
    w.meta.year=6
    EON.Creator.step(w,6)
    check(w.creator.pending and w.creator.pending.kind=="disease" and w.creator.pending.species_id==sp.id,"disease context missing")
    w.creator.influence=40
    local before=sp.infection[1]
    check(EON.Creator.choose(w,w.creator.pending.id,"heal"),"healing failed")
    check(sp.infection[1]<before and sp.parasites[1]<.2,"health pressures unchanged")
    w.meta.year=22; EON.Creator.step(w,22)
    -- Explicit high infection produces a second disease opportunity without inventing a target.
    if not w.creator.pending or w.creator.pending.kind~="disease" then
        w.creator.pending=nil; w.creator.next_offer_year=23
        sp.infection[1]=.9
        w.meta.year=23; EON.Creator.step(w,23)
    end
    check(w.creator.pending and w.creator.pending.kind=="disease","second disease context missing")
    sp.traits.immunity=.5
    sp.traits.efficiency=.6
    local old=sp.traits.efficiency
    check(EON.Creator.choose(w,w.creator.pending.id,"immunity"),"immunity intervention failed")
    check(sp.traits.immunity>.5 and sp.traits.efficiency<old,"heritable tradeoff missing")
end)


local function technology_fixture(seed)
    local w,source,r=civilization_fixture(seed)
    local v=EON.Civilization.found(w,source.id,1,1)
    check(v~=nil,"technology society founding failed")
    local town=w.civilization.settlements[1]
    town.population=500
    town.materials=200
    r.minerals=1000
    r.pollution=0
    v.tech_level=4
    v.knowledge=30
    v.culture.curiosity=.85
    v.culture.conservation=.25
    v.stability=.85
    v.technology={era=0,research=0,literacy=.3,education=.3,energy_access=.2,
        energy_reliability=.2,industry=.12,infrastructure=.2,environmental_load=0,
        cumulative_emissions=0,technologies={},history={},last_year=0}
    EON.Technology.initialize(w)
    return w,v,town,r
end

test("technological maturity advances through industrial, scientific, information and pre-space eras",function()
    local w,v,town,r=technology_fixture(9501)
    local initial_minerals,initial_pollution=r.minerals,r.pollution
    check(EON.Technology.step(w,1),"first technology year failed")
    check(v.technology.era==1,"industrial transition missing")
    check(v.technology.research==0 and v.technology.total_research>0,"research was not reset for industrial era")
    v.technology.research=1.79
    v.technology.literacy=.30
    v.technology.infrastructure=.3
    EON.Technology.step(w,2)
    check(v.technology.era==2,"scientific transition missing")
    check(v.technology.research==0,"scientific-era research was not reset")
    v.technology.research=4.19
    v.technology.literacy=.55
    v.technology.infrastructure=.65
    v.technology.industry=.45
    v.technology.energy_access=.5
    EON.Technology.step(w,3)
    check(v.technology.era==3,"information transition missing")
    check(v.technology.research==0,"information-era research was not reset")
    v.technology.research=8.49
    v.technology.literacy=.8
    v.technology.energy_access=.8
    v.technology.infrastructure=.85
    v.technology.industry=.7
    v.science = { energy_demand = 1, energy_coverage = .85 }
    EON.Technology.step(w,4)
    check(v.technology.era==3,"grid shortage should block pre-space transition")
    v.science.energy_coverage = .95
    EON.Technology.step(w,5)
    check(v.technology.era==4,"pre-space transition missing")
    check(v.technology.research==0,"pre-space research was not reset")
    check(#v.technology.history==4 and #v.technology.technologies==4,"era history incomplete")
    check(r.pollution>initial_pollution and r.minerals<initial_minerals,"industrial externalities not simulated")
    check(v.technology.cumulative_emissions>0 and v.technology.environmental_load>0,"environmental accounting missing")
    check(w.planet.climate.civilization_warming>0,"technology emissions do not affect climate")
    check(not EON.Technology.step(w,5),"duplicate annual technology update")
end)

test("technology education, infrastructure and energy remain bounded",function()
    local w,v,town,r=technology_fixture(9502)
    local materials=town.materials
    for year=1,80 do EON.Technology.step(w,year) end
    local t=v.technology
    for _,field in ipairs({"literacy","education","energy_access","energy_reliability","industry","infrastructure","environmental_load"}) do
        check(t[field]>=0 and t[field]<=1,"unbounded technology field "..field)
    end
    check(t.literacy>.3 and t.education>0,"education failed to develop")
    check(t.industry>.12 and t.infrastructure>.2,"industry or infrastructure failed to develop")
    check(town.materials<=materials,"industrial investment created materials")
    check(t.research>0 and t.energy_source~="","research or energy system missing")
end)

test("technology progression is deterministic for identical worlds",function()
    local a,va,ta,ra=technology_fixture(9503)
    local b,vb,tb,rb=technology_fixture(9503)
    for year=1,120 do
        EON.Technology.step(a,year)
        EON.Technology.step(b,year)
    end
    local x,y=va.technology,vb.technology
    check(x.era==y.era and near(x.research,y.research),"era/research diverged")
    check(near(x.literacy,y.literacy) and near(x.energy_access,y.energy_access),"education/energy diverged")
    check(near(ra.pollution,rb.pollution) and near(ra.minerals,rb.minerals),"environment diverged")
    check(#x.history==#y.history,"history diverged")
end)

test("technology schema 2 migration and save round trip preserve mature societies",function()
    local w,v,town,r=technology_fixture(9504)
    v.technology.era=3
    v.technology.research=7.25
    v.technology.literacy=.77
    v.technology.energy_access=.72
    v.technology.industry=.63
    v.technology.infrastructure=.58
    v.technology.history={{year=44,era=1,name="Индустриальная"},{year=81,era=2,name="Научная"},{year=115,era=3,name="Информационная"}}
    w.civilization.technology_last_year=115
    local previous_sys=_G.sys
    local storage={}
    local function clone(value)
        if type(value)~="table" then return value end
        local out={}
        for k,item in pairs(value) do out[k]=clone(item) end
        return out
    end
    _G.sys={save=function(slot,value) storage[slot]=clone(value); return true end,
        load=function(slot) return clone(storage[slot]) end}
    check(EON.Save.save(w,"technology"),"technology save failed")
    local loaded=EON.Save.load("technology")
    _G.sys=previous_sys
    check(loaded and loaded.meta.schema_version==2,"technology save did not load")
    local migrated=loaded.civilization.societies[1].technology
    check(migrated.era==3 and near(migrated.research,7.25) and near(migrated.literacy,.77),"mature state reset")
    check(#migrated.history==3 and loaded.civilization.technology_last_year==115,"technology history/year lost")
    check(EON.Technology.summary(loaded,v.id).name=="Глобальная координация","technology summary mismatch")
end)

test("legacy societies receive safe agrarian technology defaults",function()
    local w,v,town,r=technology_fixture(9505)
    v.technology=nil
    w.civilization.technology_last_year=nil
    check(EON.Save.migrate(w),"legacy technology migration failed")
    check(v.technology and v.technology.era==0 and v.technology.research==0,"legacy technology defaults missing")
    check(v.technology.literacy>=0 and v.technology.literacy<=1,"legacy literacy invalid")
    check(w.meta.schema_version==2,"schema changed")
end)


local function science_fixture(seed)
    local w,v,town,r=technology_fixture(seed)
    v.technology.era=1
    v.technology.literacy=.7
    v.technology.industry=.5
    v.technology.infrastructure=.7
    v.culture.curiosity=.8
    v.population=town.population
    town.food_security=1
    EON.Science.initialize(w)
    return w,v,town,r
end

test("scientific schools and universities spend materials and produce discoveries",function()
    local w,v,town,r=science_fixture(9601)
    local before=town.materials
    check(EON.Science.step(w,1),"science step missing")
    check(town.science.institute==1 and v.science.schools==1,"school not established")
    check(town.materials<before and town.science.knowledge>0,"school has no material cost or output")
    local id=town.science.focus
    v.science.progress[id]=11
    check(EON.Science.step(w,2),"second year failed")
    check(town.science.institute==2 and v.science.universities==1,"university not established")
    if id=="information" then
        check(not v.science.discoveries[id],"information prerequisite bypassed")
        v.technology.era=2
        EON.Science.step(w,3)
    end
    check(v.science.discoveries[id]~=nil,"scientific breakthrough not registered")
    check(#EON.Science.summary(w,v.id).fields==4,"science observatory incomplete")
    check(not EON.Science.step(w,w.civilization.science.last_year),"duplicate annual science update")
end)

test("procedural specialization responds to culture and produces different discoveries",function()
    local a,va,ta,ra=science_fixture(9602)
    local b,vb,tb,rb=science_fixture(9602)
    for _,v in ipairs({va,vb}) do
        v.culture.curiosity=.05
        v.technology.literacy=.35
        v.technology.industry=.95
        for k in pairs(v.science.bias) do v.science.bias[k]=0 end
    end
    va.culture.conservation=1
    vb.culture.conservation=0
    ra.pollution=.5
    rb.pollution=0
    EON.Science.step(a,1); EON.Science.step(b,1)
    check(ta.science.focus=="biology" and tb.science.focus=="engineering","context did not diversify research")
    va.science.progress.biology=1.59
    vb.science.progress.engineering=1.99
    EON.Science.step(a,2); EON.Science.step(b,2)
    check(va.science.discoveries.biology and vb.science.discoveries.engineering,"different discoveries missing")
    check(not va.science.discoveries.engineering and not vb.science.discoveries.biology,"paths identical")
end)

test("knowledge diffuses within a society and across peaceful borders but not through war",function()
    local w,a,b,ra,rb=two_civilizations(9603)
    EON.Technology.initialize(w)
    EON.Science.initialize(w)
    local c=w.civilization
    local town_a,town_b=c.settlements[1],c.settlements[2]
    local third
    for _,id in ipairs(w.planet.map.regions[ra].neighbors) do
        if id~=rb then third=id; break end
    end
    check(third,"missing neighbor")
    local extra={id="science_extra",civilization_id=a.id,region_id=third,population=20,
        materials=0,food=1,food_security=1}
    c.settlements[#c.settlements+1]=extra
    a.population=a.population+20
    EON.Science.initialize(w)
    town_a.science.knowledge=6
    town_b.science.knowledge=0
    extra.science.knowledge=0
    local rel=EON.Politics.relation(w,a.id,b.id)
    rel.treaty="peace"; rel.attitude=.4
    EON.Science.step(w,1)
    check(town_b.science.knowledge>0 and extra.science.knowledge>0,"knowledge diffusion failed")
    check(near(town_a.science.knowledge,6),"knowledge copying consumed source")
    rel.treaty="war"
    local before=town_b.science.knowledge
    EON.Science.step(w,2)
    check(near(town_b.science.knowledge,before) and town_b.science.imported==0,"knowledge crossed active war")
end)

test("finite fuel causes energy crisis and clean investment enables recovery",function()
    local w,v,town,r=science_fixture(9604)
    r.fuel_reserve=.05
    town.materials=0
    town.science.clean_capacity=0
    local before=v.stability
    EON.Science.step(w,1); EON.Science.step(w,2)
    check(r.fuel_reserve==0 and v.science.crisis,"fuel exhaustion did not cause crisis")
    check(v.science.energy_coverage<.72 and v.stability<before,"shortage did not affect society")
    check(v.science.energy_supply<=v.science.energy_demand,"energy supply exceeds demand")
    town.materials=100
    -- Mature clean capacity is a simulated infrastructure stock, not free fuel.
    town.science.clean_capacity=20
    for year=3,5 do EON.Science.step(w,year) end
    check(not v.science.crisis and v.science.clean_share>.99,"clean supply did not restore energy")
    check(r.fuel_reserve==0,"fuel reserve regenerated")
    local start,finish=false,false
    for _,e in ipairs(w.civilization.science.events) do
        if e.kind=="energy_crisis" then start=true elseif e.kind=="energy_recovery" then finish=true end
    end
    check(start and finish,"crisis history missing")
end)

test("energy shortages reduce subsequent technological research",function()
    local a,va= science_fixture(9605)
    local b,vb= science_fixture(9605)
    for _,v in ipairs({va,vb}) do
        v.science.energy_demand=1
        v.technology.research=0
    end
    va.science.energy_coverage=.1
    vb.science.energy_coverage=1
    EON.Technology.step(a,1); EON.Technology.step(b,1)
    check(va.technology.research<vb.technology.research,"energy shortage has no research impact")
    check(va.technology.energy_reliability<vb.technology.energy_reliability,"energy reliability ignores shortage")
end)

test("urban migration transfers residents and stocks without creating population",function()
    local w,v,town,r=science_fixture(9606)
    town.population=500
    town.food=5; town.materials=0; town.science.urban=.9
    local region=r.neighbors[1]
    local rr=w.planet.map.regions[region]
    rr.pollution=0; rr.disturbance=0
    r.pollution=0; r.disturbance=0
    local rural={id="rural_science",civilization_id=v.id,region_id=region,population=100,
        food=2,materials=0,food_security=1}
    w.civilization.settlements[#w.civilization.settlements+1]=rural
    v.population=600
    EON.Science.initialize(w)
    rural.science.urban=.02
    EON.Science.step(w,1)
    check(town.population>500 and rural.population<100,"urban migration missing")
    check(near(town.population+rural.population,600),"migration created residents")
    check(near(town.food+rural.food,7) and near(town.materials+rural.materials,0),"migration created stocks")
    check(v.science.urbanization>0 and v.science.urbanization<=1,"urbanization invalid")
end)

test("ecological movements respond to pollution and change conservation culture",function()
    local w,v,town,r=science_fixture(9607)
    v.science.movement=.59
    v.technology.environmental_load=1
    r.pollution=.9
    local old=v.culture.conservation
    EON.Science.step(w,1)
    check(v.science.green_policy and v.culture.conservation>old,"ecological movement had no policy effect")
    check(town.science.clean_capacity>.02,"no clean infrastructure investment")
end)

test("scientific society state and finite fuel survive schema 2 save continuation",function()
    local a,va,ta,ra=science_fixture(9608)
    for y=1,4 do EON.Science.step(a,y) end
    local function clone(x)
        if type(x)~="table" then return x end
        local out={}
        for k,v in pairs(x) do out[k]=clone(v) end
        return out
    end
    local prev=_G.sys
    local storage={}
    _G.sys={save=function(slot,value) storage[slot]=clone(value); return true end,
        load=function(slot) return clone(storage[slot]) end}
    local ok=EON.Save.save(a,"science")
    local b=EON.Save.load("science")
    _G.sys=prev
    check(ok and b and b.meta.schema_version==2,"science round trip failed")
    local vb=b.civilization.societies[1]
    local tb=b.civilization.settlements[1]
    local rb=b.planet.map.regions[1]
    check(near(ra.fuel_reserve,rb.fuel_reserve) and ta.science.institute==tb.science.institute,"fuel or institutes lost")
    check(not EON.Science.step(b,4),"saved annual guard lost")
    for y=5,20 do EON.Science.step(a,y); EON.Science.step(b,y) end
    check(near(va.science.energy_coverage,vb.science.energy_coverage) and near(ra.fuel_reserve,rb.fuel_reserve),"energy diverged after save")
    check(near(ta.science.knowledge,tb.science.knowledge) and va.science.focus==vb.science.focus,"research diverged")
    check(#a.civilization.science.events==#b.civilization.science.events,"science history diverged")
end)

test("old schema 2 worlds gain scientific fields and science runs only annually",function()
    local w=EON.WorldGen.generate(9609)
    w.civilization.science=nil
    w.planet.map.regions[1].fuel_reserve=nil
    check(EON.Save.migrate(w) and w.meta.schema_version==2,"science backfill failed")
    local fuel=w.planet.map.regions[1].fuel_reserve
    check(fuel>0 and EON.Save.migrate(w) and w.planet.map.regions[1].fuel_reserve==fuel,"fuel backfill unstable")
    local rng=EON.RNG.new(w.rng_states.biosphere)
    for i=1,3 do EON.Biosphere.season_step(w,rng) end
    check(w.civilization.science.last_year==0,"science ran during season")
    EON.Biosphere.season_step(w,rng)
    check(w.civilization.science.last_year==1,"science not integrated")
end)


test("scientific specialization and fuel deposits are reproducible and seed-dependent",function()
    local a,va=science_fixture(9610)
    local b,vb=science_fixture(9610)
    local c,vc=science_fixture(9611)
    check(near(va.science.bias.energy,vb.science.bias.energy),"seed bias not reproducible")
    check(not near(va.science.bias.energy,vc.science.bias.energy),"seed has no effect on research bias")
    check(near(a.planet.map.regions[1].fuel_reserve,b.planet.map.regions[1].fuel_reserve),"fuel seed mismatch")
    check(not near(a.planet.map.regions[1].fuel_reserve,c.planet.map.regions[1].fuel_reserve),"fuel distribution ignores seed")
end)

test("funded scientific institutes naturally reach a discovery without forcing progress",function()
    local w,v,town,r=science_fixture(9612)
    v.technology.era=2
    local before=town.materials
    for y=1,85 do EON.Science.step(w,y) end
    local discoveries=0
    for _,year in pairs(v.science.discoveries) do
        check(year>=1 and year<=85,"invalid discovery date")
        discoveries=discoveries+1
    end
    check(discoveries>=1,"no natural scientific discovery in 85 years")
    check(town.materials<before and town.science.knowledge>0,"research not funded")
end)

test("scientific discoveries improve actual farming and research efficiency",function()
    local a,va,ta,ra=science_fixture(9613)
    local b,vb,tb,rb=science_fixture(9613)
    va.science.discoveries.biology=1
    va.science.discoveries.information=1
    -- Equal demand and initial biospheres: biology should obtain the same yield with less harvest.
    EON.Civilization.step(a,1); EON.Civilization.step(b,1)
    check(ta.harvest<tb.harvest and near(ta.food_security,tb.food_security),"agricultural discovery has no effect")
    EON.Technology.step(a,1); EON.Technology.step(b,1)
    check(va.technology.research>vb.technology.research,"information discovery has no effect")
end)


test("historical cycles respond to sustained prosperity, stress and recovery",function()
    local w,v,town,r=technology_fixture(9701)
    v.population=town.population
    v.stability=.9; v.unrest=.1; town.food_security=1
    r.pollution=0; r.disturbance=0
    for year=1,10 do EON.Chronicle.step(w,year,EON.Civilization) end
    check(v.lifecycle.stage=="flourishing","prosperity missing")
    town.food_security=.2
    for year=11,13 do EON.Chronicle.step(w,year,EON.Civilization) end
    check(v.lifecycle.stage=="decline","sustained stress not recorded")
    town.food_security=1
    for year=14,18 do EON.Chronicle.step(w,year,EON.Civilization) end
    check(v.lifecycle.stage=="rebuilding","recovery not recorded")
    for year=19,23 do EON.Chronicle.step(w,year,EON.Civilization) end
    check(v.lifecycle.stage=="flourishing","society did not recover")
    EON.Chronicle.collect(w)
    local list,total=EON.Chronicle.page(w,0,"lifecycle",20)
    check(total>=4 and #list>=4,"historical phases absent")
end)

test("collapse preserves heritage and a successor requires viable biological founders",function()
    local w,v,town,r=technology_fixture(9702)
    v.knowledge=20; v.technology.literacy=.8; v.culture.conservation=.9
    v.extinct=true; v.population=0; town.population=0
    local sp
    for _,s in ipairs(w.planet.biosphere.species) do if s.id==v.species_id then sp=s end end
    check(sp~=nil,"source missing")
    EON.Chronicle.step(w,1,EON.Civilization)
    check(v.heritage and v.heritage.knowledge==20 and v.lifecycle.stage=="collapsed","heritage missing")
    check(not EON.Civilization.revive(w,v,15),"cooldown bypassed")
    sp.extinct=true
    check(not EON.Civilization.revive(w,v,16),"extinct biological species resurrected")
    sp.extinct=false; sp.populations[1]=8; sp.total_population=8
    for i=2,#sp.populations do sp.populations[i]=0 end
    r.disturbance=0; r.pollution=0
    local before=sp.populations[1]
    local child=EON.Civilization.revive(w,v,17)
    check(child and child.id~=v.id and child.predecessor_id==v.id,"successor missing")
    check(v.extinct and v.successor_id==child.id,"old civilization revived")
    check(child.knowledge==9 and child.tech_level==0 and child.technology.literacy>0,"partial inheritance missing")
    check(near(before,sp.populations[1]+child.population/100),"founders created from nothing")
    check(not EON.Civilization.revive(w,v,40),"duplicate successor")
    EON.Chronicle.collect(w)
    local found=false
    for _,e in ipairs(w.chronicle.entries) do if e.kind=="revival" then found=e.related_id~=nil end end
    check(found,"revival not linked to heritage")
end)

test("political fragmentation transfers an existing settlement and its resources",function()
    local w,v,town,r=technology_fixture(9703)
    local other={id="fragment_fixture",civilization_id=v.id,region_id=r.neighbors[1],population=120,
        food=3,materials=5,food_security=.1}
    w.civilization.settlements[#w.civilization.settlements+1]=other
    v.population=town.population+other.population
    v.stability=.1; v.unrest=.95; v.knowledge=20
    town.food_security=.4
    local total=v.population
    for y=1,8 do EON.Chronicle.step(w,y,EON.Civilization) end
    local child=w.civilization.societies[2]
    check(child and child.predecessor_id==v.id and other.civilization_id==child.id,"fragment not formed")
    check(near(v.population+child.population,total),"fragment duplicated population")
    check(other.food==3 and other.materials==5,"fragment lost stock")
    check(child.knowledge==13 and child.tech_level==3,"fragment inheritance incorrect")
    check(#w.civilization.settlements==2,"fragment created settlement")
end)

test("chronicle merges real event logs with causal links and idempotent collection",function()
    local w=EON.WorldGen.generate(9704)
    local c=w.creator
    c.log={{year=2,kind="offered",event_id=1,detail="disease"},
        {year=3,kind="chosen",event_id=1,detail="Помощь"},
        {year=6,kind="effect_complete",event_id=1,detail="heal"}}
    w.planet.climate.disaster_log={{year=4,id=1,kind="volcanic_winter",severity=.5,region_ids={1},extinctions={"example"}}}
    w.planet.biosphere.extinction_log={{year=4,species_id="example"}}
    local count=EON.Chronicle.collect(w)
    check(count==5,"missing or duplicate normalized records")
    local offered,chosen,disaster,extinction,complete
    for _,e in ipairs(w.chronicle.entries) do
        if e.kind=="offered" then offered=e elseif e.kind=="chosen" then chosen=e
        elseif e.kind=="disaster" then disaster=e elseif e.kind=="extinction" then extinction=e
        elseif e.kind=="effect_complete" then complete=e end
    end
    check(chosen.related_id==offered.id and complete.related_id==chosen.id,"creator links missing")
    check(extinction.related_id==disaster.id,"explicit extinction cause lost")
    check(EON.Chronicle.collect(w)==0,"duplicate collection")
    local page,total=EON.Chronicle.page(w,0,"creator",2)
    check(total==3 and #page==2 and page[1].kind=="effect_complete","pagination or filter incorrect")
end)

test("chronicle tracks repeated same-year events and bounded history",function()
    local w=EON.WorldGen.generate(9705)
    for year=1,420 do
        w.creator.log[#w.creator.log+1]={year=year,kind="offered",event_id=year,detail="test"}
        if #w.creator.log>128 then table.remove(w.creator.log,1) end
        EON.Chronicle.collect(w)
    end
    check(#w.chronicle.entries==384 and w.chronicle.sequence==420,"retention or sequence incorrect")
    w.creator.log[#w.creator.log+1]={year=420,kind="chosen",event_id=420,detail="choice"}
    table.remove(w.creator.log,1)
    check(EON.Chronicle.collect(w)==1 and EON.Chronicle.collect(w)==0,"same year append or rotation lost")
    local last=w.chronicle.entries[#w.chronicle.entries]
    check(last.id==421 and last.related_id==420,"same year link lost")
end)

test("chronicle migration preserves old history and saved cursor state",function()
    local w=EON.WorldGen.generate(9706)
    w.history={{kind="legacy",year=1}}
    w.chronicle=nil
    w.creator.log={{year=2,kind="offered",event_id=5,detail="legacy sign"}}
    check(EON.Save.migrate(w) and w.meta.schema_version==2,"chronicle schema migration failed")
    check(w.history[1].kind=="legacy" and #w.chronicle.entries==1,"legacy history or log lost")
    local function clone(x)
        if type(x)~="table" then return x end
        local out={}
        for k,v in pairs(x) do out[k]=clone(v) end
        return out
    end
    local old=_G.sys
    local data={}
    _G.sys={save=function(slot,value) data[slot]=clone(value); return true end,
        load=function(slot) return clone(data[slot]) end}
    local ok=EON.Save.save(w,"chronicle")
    local b=EON.Save.load("chronicle")
    _G.sys=old
    check(ok and b and b.chronicle.sequence==1 and #b.chronicle.entries==1,"save replay duplicated events")
    b.creator.log[#b.creator.log+1]={year=3,kind="observed",event_id=5,detail="declined"}
    check(EON.Chronicle.collect(b)==1 and b.chronicle.entries[2].related_id==1,"restored cursor/link failed")
end)

test("planetary historical era follows actual highest living technology",function()
    local w,v,town,r=technology_fixture(9707)
    v.population=town.population
    v.technology.era=4
    EON.Chronicle.step(w,1,EON.Civilization)
    local _,_,name=EON.Chronicle.page(w,0,"all",7)
    check(w.chronicle.era==7 and name=="Орбитальная зрелость","planetary maturity absent")
    v.extinct=true; v.population=0; town.population=0
    EON.Chronicle.step(w,2,EON.Civilization)
    check(w.chronicle.era==1 and #w.chronicle.era_history==2,"historical regression not recorded")
end)

test("chronicle lifecycle integrated into annual simulation",function()
    local w=EON.WorldGen.generate(9708)
    local rng=EON.RNG.new(w.rng_states.biosphere)
    for i=1,3 do EON.Biosphere.season_step(w,rng) end
    check(w.chronicle.last_year==0,"chronicle advanced prematurely")
    EON.Biosphere.season_step(w,rng)
    check(w.chronicle.last_year==1,"chronicle not advanced")
end)


local function maturity_fixture(seed)
    local w,v,town,r=technology_fixture(seed)
    local second={id="maturity_second",civilization_id=v.id,region_id=r.neighbors[1],
        population=100,food=4,materials=6,food_security=1}
    w.civilization.settlements[#w.civilization.settlements+1]=second
    v.population=town.population+second.population
    v.technology.era=4
    v.technology.literacy=.85; v.technology.infrastructure=.8; v.technology.industry=.8
    v.stability=.85
    town.food_security=1
    w.planet.map.regions[second.region_id].pollution=0
    r.pollution=0
    w.planet.biosphere.biomass_index=.6; w.planet.biosphere.living_species=8
    w.planet.climate.civilization_warming=.02
    EON.Science.initialize(w)
    v.science.energy_coverage=1; v.science.clean_share=.85
    v.science.crisis=false; v.science.discoveries.energy=1
    return w,v,town
end
local function planetary_year(w,y)
    w.meta.year=y
    return EON.Planetary.step(w,y)
end
test("sustainable planetary maturity requires ten consecutive years of all criteria",function()
    local w,v,town=maturity_fixture(9801)
    for y=1,9 do check(not planetary_year(w,y),"premature outcome") end
    v.science.energy_coverage=.4
    check(not planetary_year(w,10),"energy failure ignored")
    v.science.energy_coverage=1
    for y=11,19 do check(not planetary_year(w,y),"streak did not reset") end
    check(planetary_year(w,20),"sustainable outcome missing")
    local p=w.planetary
    check(p.outcome.kind=="sustainable" and p.outcome.year==20,"wrong outcome")
    check(p.outcome.stats.best.passed==6 and p.outcome.stats.best.id==v.id,"criteria not satisfied")
    check(p.achievements.prespace and p.achievements.balance and p.achievements.clean,"achievements missing")
    check(not EON.Planetary.step(w,20),"duplicate year")
end)

test("pre-space society can achieve fragile maturity under persistent environmental stress",function()
    local w,v,town=maturity_fixture(9802)
    w.planet.climate.civilization_warming=.16
    v.science.energy_coverage=.4
    for y=1,14 do check(not planetary_year(w,y),"fragile ending premature") end
    check(planetary_year(w,15) and w.planetary.outcome.kind=="fragile","fragile ending missing")
    check(w.planetary.outcome.stats.best.passed<6,"fragile world marked sustainable")
end)

test("planetary ending requires actual absence of society or biosphere over time",function()
    local a,v,town=maturity_fixture(9803)
    v.extinct=true; v.population=0
    for _,s in ipairs(a.civilization.settlements) do s.population=0 end
    for y=1,24 do check(not planetary_year(a,y),"collapse premature") end
    check(planetary_year(a,25) and a.planetary.outcome.kind=="collapse","collapse ending missing")
    local b=EON.WorldGen.generate(9804)
    b.planet.biosphere.living_species=0
    for y=1,9 do check(not planetary_year(b,y),"extinction premature") end
    check(planetary_year(b,10) and b.planetary.outcome.kind=="extinction","extinction ending missing")
    local c=EON.WorldGen.generate(9805)
    for y=1,499 do check(not planetary_year(c,y),"no-civilization ending premature") end
    check(planetary_year(c,500) and c.planetary.outcome.kind=="unrealized","unrealized ending missing")
end)

test("planetary result is frozen and endless observation continues annual simulation",function()
    local w,v,town=maturity_fixture(9806)
    check(not EON.Planetary.observe(w),"observation mode before first result")
    for y=1,10 do planetary_year(w,y) end
    check(EON.Planetary.observe(w),"endless mode missing")
    local outcome=w.planetary.outcome
    local population=outcome.stats.population
    local year=outcome.year
    town.population=town.population+100
    v.population=v.population+100
    check(not planetary_year(w,11),"second result replaced first")
    check(w.planetary.outcome==outcome and outcome.stats.population==population and outcome.year==year,"snapshot mutated")
    check(w.planetary.peak_population>population,"live stats stopped")
    local rng=EON.RNG.new(w.rng_states.biosphere)
    w.planet.biosphere.year=w.meta.year
    for i=1,4 do EON.Biosphere.season_step(w,rng) end
    check(w.meta.year==12 and w.planetary.observing and w.planetary.outcome.year==year,"simulation stopped after result")
end)

test("creator accounting tracks actual chosen costs and completed effects without duplicate payment",function()
    local w=EON.WorldGen.generate(9807)
    w.planet.map.regions[1].disturbance=.9
    w.meta.year=6
    EON.Creator.step(w,6)
    w.creator.influence=40
    local id=w.creator.pending.id
    check(EON.Creator.choose(w,id,"restore"),"creator choice failed")
    check(not EON.Creator.choose(w,id,"restore"),"duplicate choice accepted")
    for y=7,10 do w.meta.year=y; EON.Creator.step(w,y) end
    local a=EON.Planetary.summary(w).current.creator
    check(a.chosen==1 and a.spent==12 and a.completed==1 and a.lost==0,"creator accounting incorrect")
    check(a.style=="Активный Создатель","creator style incorrect")
end)

test("planetary schema 2 migration and save preserve first outcome and observation mode",function()
    local w,v=maturity_fixture(9808)
    for y=1,10 do planetary_year(w,y) end
    EON.Planetary.observe(w)
    local function clone(x)
        if type(x)~="table" then return x end
        local out={}
        for k,v in pairs(x) do out[k]=clone(v) end
        return out
    end
    local old=_G.sys
    local data={}
    _G.sys={save=function(slot,value) data[slot]=clone(value); return true end,
        load=function(slot) return clone(data[slot]) end}
    local ok=EON.Save.save(w,"planetary")
    local b=EON.Save.load("planetary")
    _G.sys=old
    check(ok and b and b.meta.schema_version==2,"planetary save failed")
    check(b.planetary.outcome.kind=="sustainable" and b.planetary.observing and b.planetary.last_year==10,"result lost")
    check(not EON.Planetary.step(b,10),"saved annual guard lost")
    local copy=EON.Planetary.summary(b)
    copy.outcome.stats.population=0
    check(b.planetary.outcome.stats.population>0,"summary aliases saved snapshot")
    local legacy=EON.WorldGen.generate(9809)
    legacy.planetary=nil; legacy.creator.accounting=nil
    legacy.creator.sequence=1
    legacy.creator.log={{kind="chosen",year=5,event_id=1,detail="Восстановить среду"}}
    check(EON.Save.migrate(legacy) and legacy.planetary and legacy.creator.accounting.spent==12,"legacy migration failed")
    check(legacy.creator.accounting.partial and legacy.creator.accounting.chosen==1,"legacy estimate not identified")
    check(EON.Save.migrate(legacy) and legacy.creator.accounting.chosen==1,"migration duplicated choices")
end)

test("planetary criteria cannot be assembled across different societies",function()
    local w,a,b,ra,rb=two_civilizations(9810)
    EON.Technology.initialize(w); EON.Science.initialize(w)
    a.technology.era=4; a.technology.literacy=.8; a.technology.infrastructure=.8
    b.science.energy_coverage=1; b.science.clean_share=1
    a.science.energy_coverage=.2; a.science.clean_share=0
    local summary=EON.Planetary.summary(w)
    for _,m in ipairs(summary.current.all) do check(not m.ready,"metrics mixed between societies") end
    for y=1,10 do check(not planetary_year(w,y),"false maturity") end
end)

test("planetary result participates in actual annual cycle and chronicle",function()
    local w=EON.WorldGen.generate(9811)
    local rng=EON.RNG.new(w.rng_states.biosphere)
    for i=1,3 do EON.Biosphere.season_step(w,rng) end
    check(w.planetary.last_year==0,"planetary check ran during season")
    EON.Biosphere.season_step(w,rng)
    check(w.planetary.last_year==1,"planetary annual check missing")
    local a,v=maturity_fixture(9812)
    for y=1,10 do planetary_year(a,y) end
    EON.Chronicle.collect(a)
    local found=false
    for _,e in ipairs(a.chronicle.entries) do if e.kind=="planetary_outcome" then found=true end end
    check(found,"outcome absent from chronicle")
end)

test("intermittent maturity criteria cannot delay the first outcome indefinitely", function()
    local world, society = maturity_fixture(9813)
    for year = 1, 29 do
        society.science.energy_coverage = year % 2 == 0 and 1 or .85
        check(not planetary_year(world, year), "premature ending")
    end
    EON.Save.migrate(world)
    society.science.energy_coverage = .85
    check(planetary_year(world, 30) and world.planetary.outcome.kind == "fragile",
        "alternating criteria stalled the outcome")
end)

test("mid-season save and reload preserve exact simulation and RNG state", function()
    local function copy(value)
        if type(value) ~= "table" then return value end
        local result = {}
        for key, item in pairs(value) do result[key] = copy(item) end
        return result
    end
    local function compare(a, b, path)
        check(type(a) == type(b), "type changed at " .. path)
        if type(a) ~= "table" then
            check(a == b, "value changed at " .. path)
            return
        end
        for key, value in pairs(a) do compare(value, b[key], path .. "." .. tostring(key)) end
        for key in pairs(b) do check(a[key] ~= nil, "extra key in " .. path) end
    end
    local function advance(world, rng, seasons)
        for _ = 1, seasons do
            EON.Biosphere.season_step(world, rng)
            world.rng_states.biosphere = rng:get_state()
        end
    end
    local world = EON.WorldGen.generate(104729)
    local rng = EON.RNG.for_biosphere(world)
    advance(world, rng, 401)
    check(#world.civilization.societies > 0 and world.planet.climate.season_index == 2,
        "checkpoint must include a civilization and a partial year")
    local file, saved
    local previous_sys = _G.sys
    _G.sys = {
        get_save_file = function(app, slot) return app .. "/" .. slot end,
        save = function(path, data) file, saved = path, copy(data); return true end,
        load = function(path) return path == file and copy(saved) or {} end
    }
    local continuous = copy(world)
    local ok, reason = EON.Save.save(world)
    local loaded, load_reason = EON.Save.load()
    _G.sys = previous_sys
    check(ok and loaded, tostring(reason or load_reason))
    check(file == "eon/eon_world", "expected a platform save path")
    compare(continuous, world, "world after save")
    compare(continuous, loaded, "world after load")
    local resumed_rng = EON.RNG.for_biosphere(loaded)
    check(resumed_rng:get_state() == rng:get_state(), "RNG did not restore its current state")
    advance(continuous, rng, 123)
    advance(loaded, resumed_rng, 123)
    compare(continuous, loaded, "world after continuation")
end)

test("version 5 dim worlds use the same light in generation and recovery", function()
    local seed=60847549
    local old,new=EON.WorldGen.generate(seed,4),EON.WorldGen.generate(seed,5)
    local weather=new.planet.climate
    check(new.meta.generator_version==5 and new.meta.schema_version==2,"wrong new world version")
    check(old.planet.climate.insolation>.65 and weather.insolation<.52,
        "dim case did not change independently of the original")
    check(weather.orbit.phase==old.planet.climate.orbit.phase and weather.orbit.period==old.planet.climate.orbit.period,
        "dim profile changed orbit sampling")
    local map,profile=EON.WorldGen.map_for_seed(seed,5)
    check(near(profile.insolation,new.planet.profile.insolation)
        and near(map.regions[1].temperature,new.planet.map.regions[1].base_temperature),
        "planet preview does not use the generated profile")
    local n=new.planet.biosphere.species[1].populations[1]
    local partial=clone(new)
    partial.planet.map,partial.planet.profile,partial.planet.biosphere=nil,nil,nil
    check(EON.Save.migrate(partial)~=nil,"dim world recovery failed")
    check(near(partial.planet.profile.insolation,profile.insolation)
        and near(partial.planet.biosphere.species[1].populations[1],n)
        and near(partial.planet.climate.insolation,weather.insolation)
        and partial.meta.generator_version==5,"dim world recovery changed its trajectory")
    local ordinary_old,ordinary_new=EON.WorldGen.generate(1466206,4),EON.WorldGen.generate(1466206)
    check(near(ordinary_old.planet.profile.insolation,ordinary_new.planet.profile.insolation),
        "normal world profile changed")
end)

test("v6 shoreline specialisation preserves legacy founders and world generation",function()
    local seed=4817534
    local legacy=EON.WorldGen.generate(seed,5)
    local current=EON.WorldGen.generate(seed)
    check(current.meta.generator_version==6 and current.meta.schema_version==2,"wrong new shoreline version")
    local function traits(world)
        for _, species in ipairs(world.planet.biosphere.species) do
            if species.id=="filter_feeder" then return species.traits end
        end
    end
    local old,new=traits(legacy),traits(current)
    check(new.manipulation>old.manipulation and new.learning>old.learning
        and new.senses<old.senses and new.sociality<old.sociality,"expected coastal tradeoff")
    local saved=clone(legacy)
    check(EON.Save.migrate(saved) and saved.meta.generator_version==5,"legacy version changed")
    check(traits(saved).manipulation==old.manipulation,"legacy founder reapplied")
    local restored={meta=clone(current.meta),planet={}}
    check(EON.Save.migrate(restored),"v6 regeneration failed")
    check(near(traits(restored).manipulation,new.manipulation)
        and near(traits(restored).senses,new.senses),"coast pattern did not regenerate")
    for i,r in ipairs(legacy.planet.map.regions) do
        check(r.biome==current.planet.map.regions[i].biome,"map changed with cognitive traits")
    end
    check(legacy.rng_states.biosphere==current.rng_states.biosphere,"changed RNG consumption")
end)

test("seeded planetary scenarios reproduce climates and rare natural outcomes",function()
    local cases = {
        {seed=2513496, outcome="extinction", limit=250},
        {seed=1675664, outcome="collapse", limit=300},
        {seed=3246599, outcome="unrealized", limit=500}
    }
    for _,case in ipairs(cases) do
        local world=EON.WorldGen.generate(case.seed,2)
        local another=EON.WorldGen.generate(case.seed,2)
        local climate=world.planet.climate
        local another_climate = another.planet.climate
        check((climate.orbit ~= nil) == (another_climate.orbit ~= nil),
            "seed did not reproduce orbital data availability")
        if climate.insolation == nil or another_climate.insolation == nil then
            check(climate.insolation == another_climate.insolation,
                "seed did not reproduce missing insolation")
        else
            check(near(climate.insolation,another_climate.insolation),
                "seed did not reproduce the initial light")
        end
        if climate.orbit then
            for key,value in pairs(climate.orbit) do
                check(value==another.planet.climate.orbit[key],"seed did not reproduce the orbit")
            end
        end
        local rng=EON.RNG.for_biosphere(world)
        for _=1,case.limit do
            EON.Biosphere.step(world,rng)
            if world.planetary.outcome then break end
        end
        local outcome=world.planetary.outcome
        if not outcome or outcome.kind~=case.outcome then
            local best_profile,best_species=nil,nil
            for _,species in ipairs(world.planet.biosphere.species) do
                local profile=EON.Civilization.sapience_profile(world,species)
                if not best_profile or profile.readiness>best_profile.readiness then
                    best_profile,best_species=profile,species
                end
            end
            error("missing naturally simulated outcome: "..case.outcome..
                " year="..tostring(world.meta.year).." societies="..tostring(#world.civilization.societies)..
                " best_species="..tostring(best_species and best_species.id)..
                " readiness="..string.format("%.3f",best_profile and best_profile.readiness or 0)..
                " eligible="..tostring(best_profile and best_profile.eligible)..
                " support="..string.format("%.3f",best_profile and best_profile.population_support or 0))
        end
        local light=climate.insolation
        local orbit=climate.orbit
        check(EON.Save.migrate(world),"orbit world no longer loads")
        check(world.planet.climate.orbit==orbit and world.planet.climate.insolation==light,
            "migration regenerated the orbit or changed its phase")
    end
end)

test("adding orbital generation does not change the climate of older worlds",function()
    local world=EON.WorldGen.generate(3246599)
    local climate=world.planet.climate
    check(climate.orbit,"test requires an orbital seed")
    climate.orbit,climate.insolation=nil,nil -- Represent the climate fields from an earlier save.
    check(EON.Save.migrate(world),"legacy climate no longer loads")
    EON.Climate.begin_year(world,world.meta.year+1)
    check(not world.planet.climate.orbit and not world.planet.climate.insolation,
        "loading assigned an orbital cycle to an existing world")
end)

test("world slots preserve the original planet and change selection only after a successful save",function()
    local slots=require "scripts.world_slots"
    local previous_sys=_G.sys
    local saved={}
    local fail_path
    _G.sys={
        get_save_file=function(app,slot) return app.."/"..slot end,
        load=function(path) return saved[path] or {} end,
        save=function(path,value)
            if path==fail_path then return false end
            saved[path]=value
            return true
        end
    }
    local original=EON.WorldGen.generate(104729)
    local initial=slots.save(1,original)
    local selected=slots.active()
    original.meta.year=37
    local second=slots.open(2,{active=1,current=original,time=1234})
    local selected_second=slots.active()
    local first=slots.open(1,{active=2,current=second,time=1234})
    local selected_first=slots.active()
    fail_path="eon/eon_world"
    local blocked_switch,blocked_reason=slots.open(2,{active=1,current=first,time=1234})
    local after_blocked=slots.active()
    fail_path="eon/eon_world_3"
    local third,reason=slots.open(3,{active=1,current=first,time=1234})
    local after_failure=slots.active()
    fail_path=nil
    local replacement=slots.open(2,{active=1,current=first,time=1234,replace=true})
    local original_after_replace=slots.load(1)
    _G.sys=previous_sys
    check(initial and selected==1,"legacy slot was not the default")
    check(second and second.meta.seed~=original.meta.seed and selected_second==2,"new slot did not persist")
    check(first and first.meta.seed==original.meta.seed and first.meta.year==37 and selected_first==1,
        "switch did not preserve current progress")
    check(not blocked_switch and blocked_reason=="current_save_failed" and after_blocked==1,
        "failed save discarded the current world")
    check(not third and reason=="new_save_failed" and after_failure==1,"failed save changed the active slot")
    check(replacement and replacement.meta.seed~=second.meta.seed and original_after_replace.meta.year==37,
        "replacement changed another slot")
end)


test("life overlays retain coast without flattening population values", function()
    local regions, baseline, signal = {}, {}, {}
    for y=1,8 do
        for x=1,16 do
            local index=(y-1)*16+x
            regions[index]={biome=x<=8 and "ocean" or "grassland"}
            baseline[index]={r=.10,g=.15,b=.22}
            signal[index]=x>=12 and {r=.25,g=.84,b=.94} or baseline[index]
        end
    end
    local ocean={r=.04,g=.16,b=.30}
    local function raster(colors,context)
        return PlanetMap.rasterize(regions,colors,104729,112,56,ocean,false,nil,true,context)
    end
    local flat, coast, peak=raster(baseline,false),raster(baseline,true),raster(signal,true)
    check(coast==raster(baseline,true), "coast context not deterministic")
    local function green(image,x)
        return image:byte((28*112+x)*4+2)
    end
    local contrast=green(coast,84)-green(coast,27)
    check(contrast>16 and contrast>green(flat,84)-green(flat,27)+14,
        "land and water do not separate under a quiet overlay")
    check(green(peak,84)>green(coast,84)+55, "strong ocean/land data lost under relief")
    check(coast:byte(4)==0 and coast:byte((28*112+56)*4+4)==255, "globe alpha changed")
end)

test("paused surface reuse includes exact renderer inputs", function()
    local region={biome="ocean",temperature=.21,climate_mean_temperature=.19,moisture=.51,elevation=.33,biomass=.14}
    local regions,colors,ocean={region},{{r=.05,g=.38,b=.76}},{r=.07,g=.16,b=.30}
    local function signature(biome,context)
        return PlanetMap.surface_signature(regions,colors,ocean,biome,context)
    end
    local original=signature(true,false)
    for _,field in ipairs({"temperature","climate_mean_temperature","moisture","elevation","biomass"}) do
        local v=region[field]
        region[field]=v+.00000000001
        check(signature(true,false)~=original,"missed map input: "..field)
        region[field]=v
    end
    check(signature(true,false)==original,"identical map inputs changed key")
    local coast,plain=signature(false,true),signature(false,false)
    region.biome="grassland"
    check(signature(false,true)~=coast and signature(false,false)==plain,"coast isolation failed")
    colors[1].g=.39
    check(signature(false,false)~=plain,"missed changed thematic color")
end)

test("planet surface raster is deterministic, round and separates ocean from land", function()
    local PlanetMap = require "scripts.planet_map"
    local regions, colors = {}, {}
    for y = 1, 8 do
        for x = 1, 16 do
            local id = (y - 1) * 16 + x
            local ocean = x <= 6 or x >= 15
            regions[id] = { id = id, x = x, y = y, biome = ocean and "ocean" or "grassland" }
            colors[id] = ocean and { r = 0.08, g = 0.28, b = 0.53 } or
                { r = 0.20, g = 0.65, b = 0.32 }
        end
    end
    local ocean_color = { r = 0.08, g = 0.28, b = 0.53 }
    local a = PlanetMap.rasterize(regions, colors, 104729, 64, 32, ocean_color, true)
    local b = PlanetMap.rasterize(regions, colors, 104729, 64, 32, ocean_color, true)
    check(#a == 64 * 32 * 4, "planet texture has the wrong byte count")
    check(a == b, "planet texture changed for the same world")
    local function pixel(x, y)
        local offset = (y * 64 + x) * 4 + 1
        return string.byte(a, offset), string.byte(a, offset + 1),
            string.byte(a, offset + 2), string.byte(a, offset + 3)
    end
    local _, _, _, edge_alpha = pixel(0, 0)
    local ocean_r, ocean_g = pixel(10, 16)
    local land_r, land_g = pixel(40, 16)
    check(edge_alpha == 0, "transparent globe corners should remain outside the planet")
    check(ocean_r < 60 and ocean_g > 45, "ocean color was not rasterized")
    check(land_g > ocean_g, "land and ocean were not visually distinguished")
end)


test("chronicle presents ecological names instead of internal identifiers", function()
    local world = EON.WorldGen.generate(92341)
    local species = world.planet.biosphere.species[1]
    world.planet.biosphere.extinction_log[#world.planet.biosphere.extinction_log + 1] = {
        year = 1, species_id = species.id
    }
    EON.Chronicle.collect(world)
    local found
    for _, entry in ipairs(world.chronicle.entries) do
        if entry.kind == "extinction" then found = entry end
    end
    check(found ~= nil, "extinction event was not collected")
    check(found.title == "Вымирание вида", "event title was not localized")
    check(found.subject_name == species.name, "chronicle subject did not use the species name")
    check(found.detail == species.name, "internal species identifier leaked into event detail")
    local _, _, era = EON.Chronicle.page(world, 0, "all", 8)
    check(era == "Биологическая эпоха", "planetary era name mismatch")
end)

test("sapience readiness combines cognitive traits, population and habitat",function()
    local w=EON.WorldGen.generate(9202)
    local s=w.planet.biosphere.species[3]
    for index=1,#s.populations do s.populations[index]=0 end
    local region=w.planet.map.regions[1]
    local biome
    for candidate,value in pairs(s.habitats) do if value>=.5 then biome=candidate; break end end
    region.biome=biome
    s.populations[1]=64
    for _,key in ipairs({"communication","memory","learning","sociality","manipulation","senses"}) do s.traits[key]=.08 end
    EON.Biosphere.recalculate(w.planet.map,w.planet.biosphere)
    local low=EON.Civilization.sapience_profile(w,s)
    check(low and not low.eligible,"weak cognitive profile was eligible")
    for _,key in ipairs({"communication","memory","learning","sociality","manipulation","senses"}) do s.traits[key]=.90 end
    local high=EON.Civilization.sapience_profile(w,s)
    check(high and high.eligible and high.readiness>low.readiness,"strong profile did not raise sapience readiness")
    check(#high.factors==6 and high.population_support>0 and high.habitat_fit>0,
        "ecological factors are missing from sapience profile")
end)

test("producer species can form a society when its emergent profile supports it",function()
    local w=EON.WorldGen.generate(9203)
    local s=w.planet.biosphere.species[1]
    local region=w.planet.map.regions[1]
    region.biome="grassland"
    s.populations[1]=4
    EON.Biosphere.recalculate(w.planet.map,w.planet.biosphere)
    local society,reason=EON.Civilization.found(w,s.id,1,1)
    check(society~=nil,"viable producer society was categorically rejected: "..tostring(reason))
    check(society.species_id==s.id,"producer society lost its biological lineage")
end)

test("manual release check reads metadata only", function()
    dofile("tests/release_check.lua")
end)

test("prologue accelerates ordinary seasons without bypassing a warning or repeating after founding", function()
    local pace=require "scripts.prologue_pace"
    local normal=.65
    local world={civilization={societies={}}}
    check(pace.interval(world,normal,true,false)==normal/6)
    check(pace.interval(world,normal,true,true)==normal)
    check(pace.interval(world,normal,false,false)==normal)
    world.civilization.societies[1]={extinct=true,population=0}
    check(pace.interval(world,normal,true,false)==normal)
    world.civilization={societies={},legacy_population=5}
    check(pace.interval(world,normal,true,false)==normal)
end)

test("first society handoff resolves the original Chronicle record in a real world", function()
    local pace=require "scripts.prologue_pace"
    local world=EON.WorldGen.generate(3874973)
    local rng=EON.RNG.for_biosphere(world)
    local last_offer
    while world.meta.year<90 and not pace.started_societies(world) do
        EON.Biosphere.season_step(world,rng)
        local offer=world.creator.pending
        if offer then
            last_offer=offer.year
            check(EON.Creator.choose(world,offer.id,"observe"))
        end
    end
    local entry,species=pace.founding_entry(world)
    check(entry and entry.year==88 and entry.region_id==97 and species=="filter_feeder")
    check(last_offer==86 and entry.society_id==world.civilization.societies[1].id)
    entry.kind="expansion"
    check(pace.founding_entry(world)==nil,"expansion cannot substitute for founding")
end)

test("genealogy uses verified links and opens any member through branches", function()
    dofile("tests/figure_family_tree.lua")
end)

test("active capacity is not a lifetime family limit", function()
    dofile("tests/figure_archive.lua")
end)

test("named founder and verified living descendant through ordinary turns and restart", function()
    dofile("tests/founding_families.lua")
end)

test("named figures are saved, without a change in aggregate history", function()
    dofile("tests/figures.lua")
end)

test("the Chronicle keeps a witnessed trading path", function()
    dofile("tests/story_route_evidence.lua")
end)

test("the Chronicle connects a real school and university without inventing legacy links", function()
    dofile("tests/story_institutions.lua")
end)

test("the Chronicle preserves one rejected resettlement option", function()
    dofile("tests/story_refuge_evidence.lua")
end)

test("the Chronicle records actual local food production", function()
    dofile("tests/story_daily_life.lua")
end)

test("a descendant continues an actual reserve without creating food", function()
    dofile("tests/figures_work.lua")
end)

test("story editor leaves routine events out of the playable sequence, not out of the record", function()
    dofile("tests/story_editor.lua")
end)

test("historical plains use layered dry ground and independent house foundations", function()
    dofile("tests/story_steppe.lua")
end)

test("historical ocean settlements show only their recorded aquatic residents", function()
    dofile("tests/story_ocean_residents.lua")
end)

test("epoch readout separates studied technology from the next target", function()
    dofile("tests/era_panel_readout.lua")
end)

test("species dossier artwork preserves frame, proportions, and source size", function()
    dofile("tests/species_dossier.lua")
end)

test("individual portrait recipes survive an ordinary birth, death and reload in two worlds", function()
    dofile("tests/figure_portrait.lua")
end)

test("dated portrait equipment follows witnessed advances without leaking future culture", function()
    dofile("tests/figure_epoch_style.lua")
    dofile("tests/figure_epoch_burrow.lua")
    dofile("tests/figure_epoch_plant.lua")
    dofile("tests/figure_epoch_history.lua")
    dofile("tests/figure_epoch_gallery.lua")
end)

test("figure shortcuts keep the selected bloodline and first recorded life separate", function()
    dofile("tests/figure_navigation.lua")
end)

test("species nomenclature agrees across retained chapters, cards and populations", function()
    dofile("tests/species_names.lua")
end)

test("revival prose distinguishes two same-named societies without inferring kinship", function()
    local V=require "scripts.chronicle_view"
    local e={source="civilization",kind="revival",year=84,region_id=7,society_id="new",predecessor_id="old"}
    local a={id="old",name="A",species_id="sp",extinct=true,successor_id="new",heritage={year=60}}
    local b={id="new",name="A",species_id="sp",origin_year=84,predecessor_id="old",extinct=true}
    local w={meta={year=170},civilization={societies={b,a}}}
    assert(V.detail(e,w)=="В 60-м году прежняя община распалась. В 84-м в регионе 7 появилось новое поселение того же вида.")
    local incomplete=V.detail(e,nil)
    a.successor_id="other"; assert(V.detail(e,w)==incomplete); a.successor_id=b.id
    a.heritage.year=86; assert(V.detail(e,w)==incomplete); a.heritage.year=60
    b.species_id="other"; assert(V.detail(e,w)==incomplete); b.species_id=a.species_id
    w.meta.year=82; assert(V.detail(e,w)==incomplete)
end)

if failed > 0 then
    io.stderr:write(string.format("RESULT: %d passed, %d failed\n", passed, failed))
    os.exit(1)
end
print(string.format("RESULT: %d passed, %d failed", passed, failed))
