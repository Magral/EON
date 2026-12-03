-- Compatibility of release-source saves with the current Lua model (not Android signing).
local RELEASES = {
    { "0.2.0", "230a4a8f3fd8588276db487f4395ae5fb1305199" },
    { "0.2.1", "c782293c66b40f18352aa85f481568782dff95ea" }
}

local function module_set(commit, platform)
    local modules = {}
    local env = setmetatable({ sys = platform }, { __index = _G })
    env.require = function(name)
        assert(name:match("^scripts%.[%w_]+$"), "unexpected fixture dependency " .. name)
        if modules[name] then return modules[name] end
        local path = name:gsub("%.", "/") .. ".lua"
        local file, file_error
        if commit then
            file, file_error = io.popen("git show " .. commit .. ":" .. path, "r")
        else
            file, file_error = io.open(path, "r")
        end
        assert(file, file_error)
        local source = file:read("*a")
        file:close()
        assert(#source > 0, "missing source: " .. tostring(commit) .. ":" .. path)
        local chunk
        if setfenv then
            chunk = setfenv(assert(loadstring(source, "@" .. path)), env)
        else
            chunk = assert(load(source, "@" .. path, "t", env))
        end
        modules[name] = chunk() or true
        return modules[name]
    end
    return env.require("scripts.eon"), env.require("scripts.world_slots")
end

local function clone(obj)
    if type(obj) ~= "table" then return obj end
    local copy = {}
    for key, value in pairs(obj) do copy[key] = clone(value) end
    return copy
end

local function equal(a, b)
    if type(a) ~= type(b) then return false end
    if type(a) ~= "table" then return a == b end
    for key, value in pairs(a) do if not equal(value, b[key]) then return false end end
    for key in pairs(b) do if a[key] == nil then return false end end
    return true
end

for _, release in ipairs(RELEASES) do
    local files = {}
    local platform = {
        get_save_file = function(app, file) return app .. "/" .. file end,
        save = function(path, object) files[path] = clone(object); return true end,
        load = function(path) return clone(files[path] or {}) end
    }
    local old, old_slots = module_set(release[2], platform)
    local current, current_slots = module_set(nil, platform)
    local first = old.WorldGen.generate(1466206)
    local rng = old.RNG.for_biosphere(first)
    for _ = 1, 103 do old.Biosphere.step(first, rng) end
    assert(first.civilization.living_societies > 0, "old fixture did not develop societies")
    assert(old_slots.save(1, first))
    local second_seed = 104729
    local second = assert(old_slots.open(2, { current = first, active = 1, time = second_seed }))
    assert(old_slots.active() == 2 and second.meta.seed ~= first.meta.seed)
    local legacy = clone(files["eon/eon_world"])
    assert(legacy.meta.schema_version == 2 and legacy.meta.save_revision == 1)
    assert(current_slots.active() == 2, "active slot not preserved")
    local loaded = assert(current_slots.load(1))
    local alt = assert(current_slots.load(2))
    assert(alt.meta.seed == second.meta.seed and alt.meta.year == second.meta.year)
    assert(loaded.meta.seed == first.meta.seed and loaded.meta.year == 103)
    assert(equal(loaded.planet, legacy.planet) and equal(loaded.civilization, legacy.civilization)
        and equal(loaded.creator, legacy.creator), "old world changed on first open")
    current.Biosphere.step(loaded, current.RNG.for_biosphere(loaded))
    assert(loaded.meta.year == 104, "existing world stopped advancing")
    assert(current_slots.save(1, loaded))
    assert(equal(files["eon/eon_world_backup"], legacy), "old save was not retained as backup")
    local updated = assert(current_slots.load(1))
    assert(updated.meta.year == 104 and updated.meta.seed == first.meta.seed)
    assert(equal(updated.planet, loaded.planet) and equal(updated.civilization, loaded.civilization))
    assert(files["eon/eon_world"].meta.save_revision == 2)
    files["eon/eon_world"].meta.year = -1
    local recovered = assert(current_slots.load(1))
    assert(recovered.meta.recovered_from_backup and recovered.meta.year == 103)
    assert(current_slots.active() == 2 and assert(current_slots.load(2)).meta.seed == second.meta.seed)
    print("Release " .. release[1] .. ": old slots, progress, first new save and backup recovery passed")
end
