package.path = "./?.lua;./?/init.lua;" .. package.path

local EON = require "scripts.eon"
local Observatory = require "scripts.observatory"
local PlanetMap = require "visual_core.planet_map"
local PlanetSurface = require "scripts.planet_surface"
local ProceduralIdentity = require "visual_core.procedural_identity"
local SpeciesPortrait = require "visual_core.species_portrait"
local SpeciesVisual = require "scripts.species_visual"
local SettlementArt = require "visual_core.settlement_art"
local WorldSlots = require "scripts.world_slots"
local UINavigation = require "scripts.ui_navigation"
local AudioSettings = require "scripts.audio_settings"
local AudioDirector = require "scripts.audio_director"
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

test("seeded phenotypes preserve roles and remain heritable", function()
    local first, repeat_world, other = EON.WorldGen.generate(818181),
        EON.WorldGen.generate(818181), EON.WorldGen.generate(818182)
    local genes = { "attack", "defense", "immunity" }
    local varied = false
    for index, species in ipairs(first.planet.biosphere.species) do
        local repeated = repeat_world.planet.biosphere.species[index]
        local alternate = other.planet.biosphere.species[index]
        check(species.role == repeated.role and species.role == alternate.role,
            "seed-specific phenotype changed an ecological role")
        for _, key in ipairs(genes) do
            local value = species.traits[key]
            check(value >= 0.05 and value <= 0.95, key .. " phenotype gene escaped [0.05,0.95]")
            check(near(value, repeated.traits[key]), "same seed changed " .. key)
            check(near(value, species.founder_traits[key]), "founder genome omitted " .. key)
            if not near(value, alternate.traits[key]) then varied = true end
        end
    end
    check(varied, "different seeds produced identical combat phenotypes")

    local legacy = EON.WorldGen.generate(818181, 2)
    for _, species in ipairs(legacy.planet.biosphere.species) do
        check(near(species.traits.attack, 0.5) and near(species.traits.defense, 0.5) and
            near(species.traits.immunity, 0.5), "legacy generator phenotype trajectory changed")
    end
end)

test("attack and defense genes affect predation fitness", function()
    local weak_predator, strong_predator = { traits = { attack = 0.2 } }, { traits = { attack = 0.8 } }
    local fragile_prey, defended_prey = { traits = { defense = 0.2 } }, { traits = { defense = 0.8 } }
    check(EON.Ecology.capture(strong_predator, fragile_prey) >
        EON.Ecology.capture(weak_predator, fragile_prey), "attack gene did not improve capture fitness")
    check(EON.Ecology.capture(strong_predator, defended_prey) <
        EON.Ecology.capture(strong_predator, fragile_prey), "defense gene did not reduce predation fitness")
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
    check(first.signature == repeat_identity.signature,…28777 tokens truncated…timate not identified")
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


test("planet surface raster is deterministic, round and separates ocean from land", function()
    local PlanetMap = require "visual_core.planet_map"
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


test("observatory navigation changes screens and preserves unrelated UI state", function()
    local state = { view = "map", selected_region = 9, selected_species = 3, history_offset = 48 }
    check(UINavigation.show(state, "civilization") and state.view == "civilization", "civilization navigation failed")
    check(UINavigation.show(state, "history") and state.history_offset == 0, "history did not reset its page")
    check(not UINavigation.show(state, "unknown") and state.view == "history", "unknown screen was accepted")
    check(state.selected_region == 9 and state.selected_species == 3, "navigation discarded selections")
end)

test("all observatory tabs have navigable screen state", function()
    local state = { view = "map" }
    for _, view in ipairs({ "map", "tree", "civilization", "technology", "science", "history", "creator", "outcome", "settings" }) do
        check(UINavigation.show(state, view) and state.view == view, "screen is not navigable: " .. view)
    end
    check(not UINavigation.show(state, "worlds"), "archive bypassed its world-slot transition")
end)

test("archive navigation returns to the screen that opened it", function()
    local state = { view = "science" }
    UINavigation.enter_worlds(state)
    check(state.view == "worlds" and state.return_view == "science", "archive did not retain return screen")
    UINavigation.close_worlds(state)
    check(state.view == "science" and state.return_view == nil, "archive close did not restore screen")
    state.view, state.return_view = "worlds", "invalid"
    UINavigation.close_worlds(state)
    check(state.view == "map", "invalid archive return screen was not safely handled")
end)

test("pause state toggles except for terminal outcomes", function()
    local state = { paused = false, view = "map" }
    local world = { planetary = { outcome = nil, observing = true } }
    check(UINavigation.toggle_pause(state, world) and state.paused, "pause did not stop simulation")
    check(not UINavigation.toggle_pause(state, world) and not state.paused, "resume did not restart simulation")
    world.planetary.outcome = "collapse"
    world.planetary.observing = false
    state.paused, state.view = true, "map"
    check(UINavigation.toggle_pause(state, world) and state.paused and state.view == "outcome",
        "terminal outcome did not remain paused on outcome screen")
end)

test("world navigation initializes paused events and terminal outcomes safely", function()
    local ordinary = UINavigation.for_world({ planetary = {}, creator = {} })
    check(ordinary.view == "map" and not ordinary.paused, "ordinary world opened in invalid state")
    local pending = UINavigation.for_world({ planetary = {}, creator = { pending = {} } })
    check(pending.view == "map" and pending.paused, "pending Creator event did not pause")
    local ended = UINavigation.for_world({ planetary = { outcome = "extinction", observing = false }, creator = {} })
    check(ended.view == "outcome" and ended.paused, "terminal world did not open on outcome")
end)


test("audio settings clamp levels, toggle mute and persist separately", function()
    local settings = AudioSettings.sanitize({ enabled = true, ambience = 4, effects = -1 })
    check(settings.ambience == 1 and settings.effects == 0, "invalid audio levels were not clamped")
    settings = AudioSettings.adjust(settings, "ambience_down")
    settings = AudioSettings.adjust(settings, "effects_up")
    check(settings.ambience == 0.9 and settings.effects == 0.1, "audio level controls stepped incorrectly")
    settings = AudioSettings.adjust(settings, "toggle")
    check(not settings.enabled, "mute control did not toggle")

    local previous_sys, storage = _G.sys, {}
    _G.sys = {
        get_save_file = function(app, filename) return app .. "/" .. filename end,
        save = function(path, value) storage[path] = value; return true end,
        load = function(path) return storage[path] end
    }
    local saved = AudioSettings.save(settings)
    local loaded = AudioSettings.load()
    _G.sys = previous_sys
    check(saved and loaded.enabled == false and loaded.ambience == 0.9 and loaded.effects == 0.1,
        "audio preferences did not round trip")
end)

test("audio routing maps biomes and crisis without replaying on stable renders", function()
    check(AudioDirector.ambience_for_biome("ocean") == "ocean", "ocean biome did not select water ambience")
    check(AudioDirector.ambience_for_biome("forest") == "forest", "forest biome did not select forest ambience")
    check(AudioDirector.ambience_for_biome("desert") == "planet", "fallback biome route changed")
    local world = {
        planet = { map = { regions = { { biome = "forest", disturbance = 0 } } },
            biosphere = { recovery_state = { active = false } }, climate = { global_temperature_anomaly = 0 } },
        planetary = { outcome = nil }
    }
    local calm = AudioDirector.resolve(world, 1)
    check(calm.ambience == "forest" and not calm.crisis, "calm world routing is incorrect")
    local initial = AudioDirector.transition(nil, calm)
    check(initial.start_ambience and not initial.start_crisis, "initial calm routing is incorrect")
    local stable = AudioDirector.transition(calm, AudioDirector.resolve(world, 1))
    check(not stable.start_ambience and not stable.start_crisis, "stable rerender retriggered audio")
    world.planet.biosphere.recovery_state.active = true
    local crisis = AudioDirector.resolve(world, 1)
    local changed = AudioDirector.transition(calm, crisis)
    check(changed.start_crisis and not changed.start_ambience, "crisis did not add a one-shot cue")
    local paused_transition = AudioDirector.transition(calm, crisis, true)
    check(not paused_transition.start_crisis, "paused simulation emitted a new crisis cue")
end)

if failed > 0 then
    io.stderr:write(string.format("RESULT: %d passed, %d failed\n", passed, failed))
    os.exit(1)
end
print(string.format("RESULT: %d passed, %d failed", passed, failed))
