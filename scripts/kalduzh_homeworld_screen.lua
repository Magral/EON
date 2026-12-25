-- Development-only birthplace screening. Not required by the game.
local M = {}

local rules = {
    tidal = {"coast", "tidal_cycle", "liquid", "chemistry", "energy", "refuge"},
    subglacial = {"ice_overhead", "liquid", "chemistry", "energy", "refuge"},
}

local function collect(records, required)
    local seen = {}
    local rule = {}
    for _, key in ipairs(required) do rule[key] = true end
    for _, fact in ipairs(records or {}) do
        assert(rule[fact.key], "unexpected fact in evaluated site")
        assert(type(fact.value) == "boolean", "fact value must be boolean")
        assert(type(fact.source) == "string" and fact.source ~= "", "fact provenance required")
        local v = seen[fact.key] or {}
        v[fact.value and "yes" or "no"] = true
        seen[fact.key] = v
    end
    local absent, negative, conflicting = {}, {}, {}
    for _, key in ipairs(required) do
        local v = seen[key]
        if not v then absent[#absent + 1] = key
        elseif v.yes and v.no then conflicting[#conflicting + 1] = key
        elseif v.no then negative[#negative + 1] = key end
    end
    local state = #negative > 0 and "fail" or "unknown"
    if #negative == 0 and #conflicting == 0 and #absent == 0 then state = "pass" end
    return {state = state, absent = absent, negative = negative, conflicting = conflicting}
end

-- Facts always come from a single site and separate habitat windows.
-- No truth about liquid water follows from a surface render mask.
function M.kalduzh(sites)
    local results, seen = {}, {}
    for _, site in ipairs(sites) do
        local id, niche, window = site.region_id, site.niche_id, site.window_id
        assert(type(id) == "number" and id > 0 and id == math.floor(id), "invalid site id")
        assert(type(window) == "string" and window ~= "", "site window required")
        assert(type(niche) == "string" and niche ~= "", "site niche required")
        local region = seen[id] or {}
        local windows = region[niche] or {}
        assert(not windows[window], "duplicate site window")
        windows[window], region[niche], seen[id] = true, windows, region
        results[#results + 1] = {region_id = id, niche_id = niche, window_id = window, tidal = collect(site.tidal, rules.tidal),
            subglacial = collect(site.subglacial, rules.subglacial)}
    end
    table.sort(results, function(a, b)
        if a.region_id ~= b.region_id then return a.region_id < b.region_id end
        if a.niche_id ~= b.niche_id then return a.niche_id < b.niche_id end
        return a.window_id < b.window_id
    end)
    local counts = {tidal = {pass = 0, fail = 0, unknown = 0},
        subglacial = {pass = 0, fail = 0, unknown = 0}}
    for _, site in ipairs(results) do
        for _, habitat in ipairs({"tidal", "subglacial"}) do
            local state = site[habitat].state
            counts[habitat][state] = counts[habitat][state] + 1
        end
    end
    return results, counts
end

-- Current v6 supplies coastal adjacency, but not a verified tidal cycle,
-- liquid below the ice, source of food/energy, or compatible chemistry.
-- A coast=false is valid because the design's tidal niche requires a
-- straddled land-water boundary at this resolution.
function M.v6_sites(map)
    local sites = {}
    for _, r in ipairs(map.regions) do
        local ocean, coast = r.biome == "ocean", false
        for _, other in ipairs(r.neighbors) do
            if (map.regions[other].biome == "ocean") ~= ocean then coast = true; break end
        end
        sites[#sites + 1] = {region_id = r.id, niche_id = "v6:unresolved", window_id = "v6:start", tidal = {
            {key = "coast", value = coast, source = "v6:map-biome-adjacency"},
        }}
    end
    return sites
end

return M
