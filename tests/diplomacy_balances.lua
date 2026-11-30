package.path = "./?.lua;./?/init.lua;" .. package.path
local EON = require "scripts.eon"

local function check(value, message) assert(value, message) end
local function near(a, b) return math.abs(a - b) <= 0.00001 end
local function stocks(world)
    local food, materials = 0, 0
    for _, settlement in ipairs(world.civilization.settlements) do
        food = food + (settlement.food or 0)
        materials = materials + (settlement.materials or 0)
    end
    return food, materials
end
local function residents(world)
    local total = 0
    for _, settlement in ipairs(world.civilization.settlements) do total = total + settlement.population end
    return total
end
local function scenario(seed)
    local world = EON.WorldGen.generate(seed)
    local map, biosphere = world.planet.map, world.planet.biosphere
    local first, second = 1, map.regions[1].neighbors[1]
    for _, region_id in ipairs({ first, second }) do
        map.regions[region_id].biome = "grassland"
        biosphere.species[1].populations[region_id] = 60
    end
    biosphere.species[3].habitats.grassland = 1
    biosphere.species[6].habitats.grassland = 1
    biosphere.species[3].populations[first] = 8
    biosphere.species[6].populations[second] = 8
    EON.Biosphere.recalculate(map, biosphere)
    EON.Civilization.initialize(world)
    local a = assert(EON.Civilization.found(world, biosphere.species[3].id, first, 0))
    local b = assert(EON.Civilization.found(world, biosphere.species[6].id, second, 0))
    EON.Politics.initialize(world)
    return world, a, b
end

local trade_world, a, b = scenario(9302)
local settlement_a, settlement_b = trade_world.civilization.settlements[1], trade_world.civilization.settlements[2]
settlement_a.food, settlement_b.food = 4, 0.01
settlement_a.materials, settlement_b.materials = 2, 0.01
local food_before, materials_before = stocks(trade_world)
local residents_before = residents(trade_world)
EON.Politics.step(trade_world, 1)
local food_after, materials_after = stocks(trade_world)
check(near(food_before, food_after), "trade created or destroyed food")
check(near(materials_before, materials_after), "trade created or destroyed materials")
check(near(residents_before, residents(trade_world)), "trade created or removed residents")
check(#trade_world.civilization.politics.trade_routes > 0, "trade route was not recorded")

local war_world, attacker, defender = scenario(9304)
attacker.tech_level, defender.tech_level = 2, 2
attacker.population, defender.population = 100, 100
local town_a, town_b = war_world.civilization.settlements[1], war_world.civilization.settlements[2]
town_a.population, town_b.population = 100, 100
town_a.food, town_b.food = 4, 0.01
local relation = EON.Politics.relation(war_world, attacker.id, defender.id)
relation.tension = 0.95
EON.Politics.step(war_world, 1)
check(relation.treaty == "war", "war scenario did not reach war")
local previous_residents = residents(war_world)
local previous_food = stocks(war_world)
for year = 2, 10 do
    EON.Politics.step(war_world, year)
    local current_residents = residents(war_world)
    local current_food = stocks(war_world)
    check(current_residents <= previous_residents + 0.00001, "war created residents")
    check(current_food <= previous_food + 0.00001, "war created food")
    previous_residents, previous_food = current_residents, current_food
end
check(relation.treaty == "peace", "war did not reach peace")
local saw_war, saw_peace = false, false
for _, event in ipairs(war_world.civilization.politics.events) do
    if event.kind == "war" then saw_war = true end
    if event.kind == "peace" then saw_peace = true end
end
check(saw_war and saw_peace, "war/peace consequences missing from history")

io.stdout:write("PASS diplomacy conserves exchanged stocks and war does not create resources or population\n")
