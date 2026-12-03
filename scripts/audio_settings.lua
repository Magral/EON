local M = {}
local PATH = "eon_audio_settings"

local DEFAULTS = {
    enabled = true,
    ambience = 0.45,
    effects = 0.65
}

local function unit(value, fallback)
    value = tonumber(value)
    if not value or value ~= value then return fallback end
    return math.max(0, math.min(1, value))
end

function M.defaults()
    return { enabled = true, ambience = DEFAULTS.ambience, effects = DEFAULTS.effects }
end

function M.sanitize(value)
    value = type(value) == "table" and value or {}
    return {
        enabled = value.enabled ~= false,
        ambience = unit(value.ambience, DEFAULTS.ambience),
        effects = unit(value.effects, DEFAULTS.effects)
    }
end

function M.load()
    local data = {}
    if sys and sys.get_save_file and sys.load then
        local ok, loaded = pcall(sys.load, sys.get_save_file("eon", PATH))
        if ok and type(loaded) == "table" then data = loaded end
    end
    return M.sanitize(data)
end

function M.adjust(settings, action)
    local next = M.sanitize(settings)
    if action == "toggle" then
        next.enabled = not next.enabled
    elseif action == "ambience_down" then
        next.ambience = math.max(0, next.ambience - 0.1)
    elseif action == "ambience_up" then
        next.ambience = math.min(1, next.ambience + 0.1)
    elseif action == "effects_down" then
        next.effects = math.max(0, next.effects - 0.1)
    elseif action == "effects_up" then
        next.effects = math.min(1, next.effects + 0.1)
    end
    next.ambience = math.floor(next.ambience * 100 + 0.5) / 100
    next.effects = math.floor(next.effects * 100 + 0.5) / 100
    return next
end

function M.save(settings)
    if not (sys and sys.get_save_file and sys.save) then return false, "storage_unavailable" end
    local ok, result, reason = pcall(sys.save, sys.get_save_file("eon", PATH), M.sanitize(settings))
    if not ok then return false, tostring(result) end
    if not result then return false, reason or "save_failed" end
    return true
end

return M
