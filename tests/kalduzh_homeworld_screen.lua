-- Run at project root: luajit tests/kalduzh_homeworld_screen.lua
local EON = require "scripts.eon"
local Screen = require "tests.homeworld_screen"
local keys = {"ice_overhead", "liquid", "chemistry", "energy", "refuge"}
local function facts(list, absent)
    local out = {}
    for _, key in ipairs(list) do
        if key ~= absent then out[#out + 1] = {key = key, value = true, source = "controlled-fixture"} end
    end
    return out
end

local tidal = facts({"coast", "tidal_cycle", "liquid", "chemistry", "energy", "refuge"})
local a, c = Screen.kalduzh({{region_id = 2, niche_id = "local-pocket", window_id = "same-window", subglacial = facts(keys)}, {region_id = 1, niche_id = "local-pocket", window_id = "same-window", tidal = tidal}})
assert(a[1].region_id == 1 and a[1].tidal.state == "pass" and a[2].subglacial.state == "pass")
assert(c.tidal.pass == 1 and c.subglacial.pass == 1)
print("PASS independent verified site fixtures")

local no_liquid = facts(keys, "liquid")
no_liquid[#no_liquid + 1] = {key = "liquid", value = false, source = "negative-fixture"}
local clash = facts(keys)
clash[#clash + 1] = {key = "energy", value = false, source = "conflicting-fixture"}
local b, count = Screen.kalduzh({
    {region_id = 8, niche_id = "local-pocket", window_id = "same-window", subglacial = facts(keys, "energy")},
    {region_id = 9, niche_id = "local-pocket", window_id = "same-window", subglacial = facts(keys, "chemistry")},
    {region_id = 2, niche_id = "local-pocket", window_id = "same-window", subglacial = no_liquid},
    {region_id = 4, niche_id = "local-pocket", window_id = "same-window", subglacial = clash},
})
assert(count.subglacial.pass == 0 and count.subglacial.fail == 1 and count.subglacial.unknown == 3)
assert(b[1].region_id == 2 and b[1].subglacial.negative[1] == "liquid")
assert(b[2].region_id == 4 and b[2].subglacial.conflicting[1] == "energy")
assert(b[3].subglacial.absent[1] == "energy" and b[4].subglacial.absent[1] == "chemistry")
assert(not pcall(Screen.kalduzh, {{region_id = 1, niche_id = "local-pocket", window_id = "same-window"}, {region_id = 1, niche_id = "local-pocket", window_id = "same-window"}}))
local separated, overlap = Screen.kalduzh({
    {region_id = 5, niche_id = "local-pocket", window_id = "summer", subglacial = facts(keys, "energy")},
    {region_id = 5, niche_id = "local-pocket", window_id = "winter", subglacial = facts(keys, "liquid")},
})
assert(overlap.subglacial.pass == 0 and overlap.subglacial.unknown == 2)
assert(separated[1].subglacial.absent[1] == "energy" and separated[2].subglacial.absent[1] == "liquid")
local pockets, pore_counts = Screen.kalduzh({
    {region_id = 5, niche_id = "A", window_id = "summer", subglacial = facts(keys, "energy")},
    {region_id = 5, niche_id = "B", window_id = "summer", subglacial = facts(keys, "liquid")},
})
assert(pore_counts.subglacial.pass == 0 and pockets[2].niche_id == "B")
print("PASS rejection, conflict, missing information and no evidence mixing across sites/windows")

local function compare(a, b)
    for k, v in pairs(a) do
        if type(v) == "table" then assert(type(b[k]) == "table"); compare(v, b[k])
        else assert(v == b[k], tostring(k)) end
    end
    for k in pairs(b) do assert(a[k] ~= nil, tostring(k)) end
end
for _, seed in ipairs({733103, 1152019, 3874973}) do
    local world = EON.WorldGen.generate(seed)
    local clean = EON.WorldGen.generate(seed)
    local rows, n = Screen.kalduzh(Screen.v6_sites(world.planet.map))
    assert(#rows == 128 and n.subglacial.unknown == 128 and n.tidal.pass == 0)
    assert(n.tidal.unknown > 0 and n.tidal.fail > 0)
    compare(world, clean)
    print(("v6 %d: tidal fail=%d unknown=%d; subglacial unknown=%d"):format(seed,
        n.tidal.fail, n.tidal.unknown, n.subglacial.unknown))
end
print("PASS no v6 certification and no change to world/RNG")
