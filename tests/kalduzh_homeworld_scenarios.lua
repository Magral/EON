-- Run at project root: luajit tests/kalduzh_homeworld_scenarios.lua
local E = require "scripts.eon"
local Model = require "tests.homeworld_scenario"
local function same(a, b)
    for key, v in pairs(a) do
        if type(v) == "table" then same(v, assert(b[key])) else assert(v == b[key], tostring(key)) end
    end
    for key in pairs(b) do assert(a[key] ~= nil) end
end
local seed = 1152019
local rng = E.RNG.new(seed)
local mark = rng:get_state()
local clean = E.WorldGen.generate(seed)
local original_map = E.WorldGen.map_for_seed(seed)
local map = E.WorldGen.map_for_seed(seed)
local calm = {water=.71,tide_strength=.12,surface_warmth=.25,deep_heat=.75,salts=.52,substrate=.72}
local shore = {water=.49,tide_strength=.65,surface_warmth=.65,deep_heat=.22,salts=.54,substrate=.68}
local shore_echo = Model.inspect(seed, shore)
local cold_echo = Model.inspect(seed, calm)
local n1,n2=shore_echo.counts,cold_echo.counts
assert(n1.tidal.pass > 0 and n1.subglacial.pass == 0)
assert(n2.subglacial.pass > 0 and n2.tidal.pass == 0)
Model.project(map, calm)
same(map, original_map)
local reversed = E.WorldGen.map_for_seed(seed)
for _, r in ipairs(reversed.regions) do
    for i = 1, math.floor(#r.neighbors / 2) do
        local j = #r.neighbors - i + 1
        r.neighbors[i], r.neighbors[j] = r.neighbors[j], r.neighbors[i]
    end
end
same(Model.project(reversed, calm), Model.project(map, calm))
same(Model.inspect(seed), Model.inspect(seed))
same(E.WorldGen.generate(seed), clean)
assert(mark == rng:get_state())
print(("PASS same geography, different authored profiles: %d tidal sites or %d subglacial sites")
    :format(n1.tidal.pass,n2.subglacial.pass))

for _, case in ipairs({
    {ref=calm,key="water",value=.10,habitat="subglacial"},
    {ref=calm,key="deep_heat",value=.10,habitat="subglacial"},
    {ref=calm,key="substrate",value=.10,habitat="subglacial"},
    {ref=calm,key="salts",value=.95,habitat="subglacial"},
    {ref=shore,key="tide_strength",value=.05,habitat="tidal"},
    {ref=shore,key="salts",value=.04,habitat="tidal"},
}) do
    local changed={}
    for k,v in pairs(case.ref) do changed[k]=v end
    changed[case.key]=case.value
    assert(Model.inspect(seed,changed).counts[case.habitat].pass == 0,case.key)
end

local tidal,deep,none = 0,0,0
for i=1,64 do
    local n = Model.inspect(i * 104729).counts
    if n.tidal.pass>0 then tidal=tidal+1 end
    if n.subglacial.pass>0 then deep=deep+1 end
    if n.tidal.pass==0 and n.subglacial.pass==0 then none=none+1 end
end
assert(tidal>0 and deep>0 and none>0)
print(("PASS seeded 64 scenario candidates: tidal=%d, subglacial=%d, neither=%d"):format(tidal,deep,none))
print("PASS isolated model; current world and its RNG stayed unchanged")
