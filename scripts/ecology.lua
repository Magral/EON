-- Aggregated fictional ecological interactions, deterministic Lua 5.1.
local M = {}
local function clamp(x, lo, hi) return math.max(lo, math.min(hi, x)) end
local function unit(x, default) return clamp(tonumber(x) or default or 0, 0, 1) end
local function pop(s, r) return s.extinct and 0 or math.max(0, s.populations[r] or 0) end
local function log(state, event)
    state.events[#state.events + 1] = event
    if #state.events > 128 then table.remove(state.events, 1) end
end
local function index(b)
    local ids = {}
    for _, s in ipairs(b.species) do ids[s.id] = s end
    return ids
end
local COGNITIVE_DEFAULTS = {
    producer = { communication=.18, memory=.24, learning=.18, sociality=.46, manipulation=.24, senses=.30 },
    herbivore = { communication=.30, memory=.38, learning=.30, sociality=.46, manipulation=.18, senses=.52 },
    omnivore = { communication=.42, memory=.48, learning=.44, sociality=.48, manipulation=.30, senses=.56 },
    predator = { communication=.30, memory=.48, learning=.40, sociality=.30, manipulation=.16, senses=.70 }
}
function M.init_species(s, n, newborn)
    s.traits = s.traits or {}
    for _, key in ipairs({"attack", "defense", "immunity"}) do
        s.traits[key] = unit(s.traits[key], 0.5)
        if s.founder_traits then s.founder_traits[key] = unit(s.founder_traits[key], s.traits[key]) end
    end
    local defaults = COGNITIVE_DEFAULTS[s.role] or COGNITIVE_DEFAULTS.herbivore
    for key, value in pairs(defaults) do
        s.traits[key] = unit(s.traits[key], value)
        if s.founder_traits then s.founder_traits[key] = unit(s.founder_traits[key], value) end
    end
    s.infection = newborn and {} or (s.infection or {})
    s.parasites = newborn and {} or (s.parasites or {})
    for r = 1, n do
        s.infection[r] = newborn and 0 or unit(s.infection[r])
        s.parasites[r] = newborn and 0 or unit(s.parasites[r])
    end
end
function M.initialize(world)
    local b, map = world.planet.biosphere, world.planet.map
    b.interactions = b.interactions or { events = {}, diet_changes = 0 }
    local state = b.interactions
    state.events = state.events or {}
    state.diet_changes = tonumber(state.diet_changes) or 0
    for _, s in ipairs(b.species) do M.init_species(s, #map.regions, false) end
    for _, r in ipairs(map.regions) do
        r.disease_pressure = unit(r.disease_pressure)
        r.parasite_pressure = unit(r.parasite_pressure)
        r.symbiosis = unit(r.symbiosis)
        r.niche_pressure = unit(r.niche_pressure)
    end
    return state
end
function M.capture(predator, prey)
    return clamp(1 + 0.65 * ((predator.traits.attack or 0.5) - (prey.traits.defense or 0.5)), 0.35, 1.65)
end
function M.niche_overlap(a, b)
    local ta, tb = a.traits, b.traits
    local gap = math.abs((ta.thermal_optimum or 0.5) - (tb.thermal_optimum or 0.5)) +
        math.abs((ta.moisture_optimum or 0.5) - (tb.moisture_optimum or 0.5))
    return clamp(1 - gap * 0.8, 0.20, 1)
end
local function edible(a, b)
    if a.id == b.id or b.extinct or b.trophic_level >= a.trophic_level then return false end
    if a.role == "producer" then return false end
    if a.role == "herbivore" then return b.role == "producer" end
    if a.role == "predator" then return b.role ~= "producer" end
    return true
end
function M.refresh_diets(world, year)
    local b, map = world.planet.biosphere, world.planet.map
    local state = b.interactions
    for _, a in ipairs(b.species) do
        if not a.extinct and a.role ~= "producer" then
            local known, candidates = {}, {}
            for _, id in ipairs(a.diet) do known[id] = true end
            for _, prey in ipairs(b.species) do
                if edible(a, prey) then
                    local score = 0
                    for r = 1, #map.regions do
                        local n = pop(a, r)
                        if n > 0.01 then score = score + n * pop(prey, r) end
                    end
                    if score > 0.001 then
                        score = score * M.capture(a, prey) * (known[prey.id] and 1.15 or 1)
                        candidates[#candidates + 1] = { id = prey.id, score = score }
                    end
                end
            end
            table.sort(candidates, function(x, y)
                if x.score == y.score then return x.id < y.id end
                return x.score > y.score
            end)
            local new, selected = {}, {}
            for i = 1, math.min(4, #candidates) do
                if candidates[i].score >= candidates[1].score * 0.08 then
                    new[#new + 1] = candidates[i].id
                    selected[candidates[i].id] = true
                end
            end
            local changed = #new ~= #a.diet
            for _, id in ipairs(a.diet) do if not selected[id] then changed = true end end
            if changed then
                local old = table.concat(a.diet, ",")
                a.diet = new
                state.diet_changes = state.diet_changes + 1
                log(state, {kind="diet",year=year,species_id=a.id,before=old,after=table.concat(new,",")})
            end
        end
    end
end
function M.coevolve(world, year)
    local b, map = world.planet.biosphere, world.planet.map
    local by_id, attack, defense = index(b), {}, {}
    for _, predator in ipairs(b.species) do
        if not predator.extinct and predator.role ~= "producer" then
            for _, id in ipairs(predator.diet) do
                local prey = by_id[id]
                if prey and not prey.extinct then
                    local overlap, prey_pressure = 0, 0
                    for r = 1, #map.regions do
                        local a, p = pop(predator, r), pop(prey, r)
                        if a > 0.01 and p > 0.01 then
                            overlap = overlap + a * p / (p + 4)
                            prey_pressure = prey_pressure + p * a / (a + 4)
                        end
                    end
                    attack[predator.id] = (attack[predator.id] or 0) +
                        overlap / math.max(1, predator.total_population or 0) * (0.4 + prey.traits.defense * 0.6)
                    defense[prey.id] = (defense[prey.id] or 0) + prey_pressure / math.max(1, prey.total_population or 0)
                end
            end
        end
    end
    for _, s in ipairs(b.species) do
        if not s.extinct then
            local disease, weight = 0, 0
            for r = 1, #map.regions do
                local n = pop(s, r)
                disease = disease + n * (s.infection[r] + s.parasites[r])
                weight = weight + n
            end
            local pressures = {attack[s.id] or 0, defense[s.id] or 0, disease / math.max(1, weight)}
            for i, key in ipairs({"attack","defense","immunity"}) do
                local old = s.traits[key]
                local value = unit(old + 0.012 * math.min(1, pressures[i]) * (1-old) - 0.001*(old-0.5))
                s.traits[key] = value
                if math.abs(value-old) >= 0.001 then
                    log(b.interactions,{kind="coevolution",year=year,species_id=s.id,trait=key,from=old,to=value})
                end
            end
        end
    end
end
function M.season(world, scale)
    local b, map = world.planet.biosphere, world.planet.map
    scale = scale or 0.25
    local disease_total, parasite_total, symbiosis_total, niche_total = 0,0,0,0
    local snapshot = {}
    for _, s in ipairs(b.species) do
        local old = {}
        for r = 1, #map.regions do old[r] = s.infection[r] end
        snapshot[s.id] = old
    end
    for r, region in ipairs(map.regions) do
        local cap = math.max(1, region.capacity or 1)
        local occupied, producers, guild = {}, {}, {}
        local total = 0
        for _, s in ipairs(b.species) do
            local n = pop(s, r)
            if n > 0 then
                local item = {s=s,n=n}
                occupied[#occupied+1] = item
                total = total + n
                local level = s.trophic_level
                guild[level] = (guild[level] or 0) + n
                if s.role == "producer" then producers[#producers+1] = item end
            else
                s.infection[r], s.parasites[r] = 0,0
            end
        end
        local mutual = {}
        for i = 1, #producers do
            local a = producers[i]
            for j = i+1, #producers do
                local c = producers[j]
                local complement = 1 - M.niche_overlap(a.s,c.s)
                if complement > 0.04 then
                    mutual[a.s.id] = (mutual[a.s.id] or 0) + complement*c.n/(c.n+5)
                    mutual[c.s.id] = (mutual[c.s.id] or 0) + complement*a.n/(a.n+5)
                end
            end
        end
        local d,p,m,crowd = 0,0,0,0
        for _, item in ipairs(occupied) do
            local s,n = item.s,item.n
            local density = clamp(n/cap,0,1)
            local immunity = s.traits.immunity
            local infected = snapshot[s.id][r]
            local imported = 0
            for _, neighbor in ipairs(region.neighbors or {}) do
                imported = imported + (snapshot[s.id][neighbor] or 0)
            end
            imported = imported / math.max(1,#(region.neighbors or {}))
            local next_infection = unit(infected + scale*((1-infected)*(0.10*density*infected + 0.035*imported +
                0.012*density*(region.disturbance or 0))*(1-immunity*0.65)-infected*(0.12+immunity*0.16)))
            local burden = s.parasites[r]
            local next_parasites = unit(burden + scale*(0.10*density*(1-burden)*(1-immunity*0.7)-burden*(0.15+immunity*0.12)))
            s.infection[r],s.parasites[r] = next_infection,next_parasites
            local benefit = clamp(mutual[s.id] or 0,0,0.5)
            local crowding = clamp((guild[s.trophic_level] or 0)/cap-0.85,0,1)
            local habitat = s.habitats and s.habitats[region.biome] or 0.05
            local loss = crowding*(0.018+0.065*(1-habitat))
            local health_loss = next_infection*0.075 + next_parasites*0.035
            s.populations[r] = math.max(0,n*(1+scale*(benefit*0.045-loss-health_loss)))
            d,p,m,crowd = d+n*next_infection,p+n*next_parasites,m+n*benefit,crowd+n*crowding
        end
        local denom = math.max(1,total)
        region.disease_pressure,region.parasite_pressure = d/denom,p/denom
        region.symbiosis,region.niche_pressure = m/denom,crowd/denom
        disease_total,parasite_total = disease_total+region.disease_pressure,parasite_total+region.parasite_pressure
        symbiosis_total,niche_total = symbiosis_total+region.symbiosis,niche_total+region.niche_pressure
    end
    local n = math.max(1,#map.regions)
    local state = b.interactions
    state.disease,state.parasites = disease_total/n,parasite_total/n
    state.symbiosis,state.niche_pressure = symbiosis_total/n,niche_total/n
end
return M
