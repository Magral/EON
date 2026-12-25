-- Experimental authored niche model. Values are game indices, not measurements.
-- Never use for an already created world, v6 claims, or automatic race admission.
local E = require "scripts.eon"
local Screen = require "scripts.kalduzh_homeworld_screen"
local M = {}

local function make_facts(source, values)
    local out = {}
    local order = {"coast", "tidal_cycle", "ice_overhead", "liquid", "chemistry", "energy", "refuge"}
    for _, key in ipairs(order) do
        if values[key] ~= nil then out[#out + 1] = {key = key, value = values[key], source = source} end
    end
    return out
end

function M.profile(seed)
    local r = E.RNG.new(seed):fork("eon.niche.kalduzh.experimental.v1")
    return {
        water = r:float(), tide_strength = r:float(),
        surface_warmth = r:float(), deep_heat = r:float(),
        salts = r:float(), substrate = r:float(),
    }
end

-- Returns a projection only; geometry and incoming parameters are not changed.
function M.project(map, profile, window)
    for _, key in ipairs({"water","tide_strength","surface_warmth","deep_heat","salts","substrate"}) do
        local v = profile[key]
        assert(type(v) == "number" and v >= 0 and v <= 1, "invalid scenario parameter " .. key)
    end
    window = window or {}
    local window_id = window.id or "model:annual"
    local sites = {}
    for _, region in ipairs(map.regions) do
        local is_ocean = region.biome == "ocean"
        local ocean_edges, land_edges = 0, 0
        for _, other in ipairs(region.neighbors) do
            if map.regions[other].biome == "ocean" then ocean_edges = ocean_edges + 1
            else land_edges = land_edges + 1 end
        end
        local temperature = region.climate_mean_temperature or region.base_temperature
        assert(type(temperature) == "number", "initial climate required")
        local surface = math.max(0, math.min(1, .70 * temperature + .30 * profile.surface_warmth +
            (window.surface_delta or 0)))
        local coastal = is_ocean and land_edges > 0
        local deep = is_ocean and ocean_edges >= 2 and region.elevation < .40
        -- Independent controls are combined before screening, not rolled as
        -- readiness flags. Cold and depth trade off with retained liquid.
        local deep_warmth = .75 * profile.deep_heat + .25 * surface
        local coast_wet = profile.water >= .32 and surface >= .32 and surface <= .78
        local sub_liquid = profile.water >= .46 and deep_warmth >= .47
        local surface_exchange = profile.tide_strength * (.58 + .14 * ocean_edges) * (window.exchange_scale or 1)
        local coast_salts = profile.salts * (.83 + .05 * land_edges)
        local deep_salts = profile.salts * (.93 + .04 * ocean_edges)
        local coast_energy = surface_exchange * (.54 + .46 * profile.substrate)
        local deep_energy = profile.deep_heat * profile.substrate
        sites[#sites + 1] = {region_id = region.id, niche_id = "tidal-margin", window_id = window_id,
            tidal = make_facts("k2:test-scenario-v1", {
                coast = coastal,
                tidal_cycle = coastal and surface_exchange >= .38,
                liquid = coastal and coast_wet,
                chemistry = coast_salts >= .28 and coast_salts <= .74,
                energy = coastal and coast_energy >= .29,
                refuge = coastal and ocean_edges >= 1 and surface_exchange <= .72,
            })}
        sites[#sites + 1] = {region_id = region.id, niche_id = "deep-basin", window_id = window_id,
            dark_source={region_id=region.id,window_id=window_id,deep_heat=profile.deep_heat,
                substrate=profile.substrate,salts=deep_salts,flux=deep_energy},
            subglacial = make_facts("k2:test-scenario-v1", {
                ice_overhead = deep and surface <= .34,
                liquid = deep and sub_liquid,
                chemistry = deep_salts >= .24 and deep_salts <= .66,
                energy = deep and deep_energy >= .30,
                refuge = deep and profile.deep_heat <= .92 and region.elevation >= .18,
            })}
    end
    return sites
end

function M.inspect(seed, override)
    local map = E.WorldGen.map_for_seed(seed)
    local profile = override or M.profile(seed)
    local results, counts = Screen.kalduzh(M.project(map, profile))
    return {seed = seed, model = "k2:test-scenario-v1", profile = profile,
        results = results, counts = counts}
end

return M
