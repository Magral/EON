-- Targeted G16 end-to-end simulation probe, separate from normal CI.
-- This is a naturally generated world: no populations, orbit or outcomes are edited.
local E = require "scripts.eon"
local view = require "scripts.outcome_view"
local seed = 216579572
local version=tonumber(arg[1]) or 5
assert(version==5 or version==6,"expected generator 5 or 6")
local world = E.WorldGen.generate(seed, version)
local rng = E.RNG.for_biosphere(world)
assert(world.meta.generator_version==version and world.planet.climate.insolation<.45,
    "the selected seed must generate a new dim world")

while world.planetary.no_life_years<5 and world.meta.year<240 do
    assert(not world.planetary.outcome,"unexpected first outcome")
    E.Biosphere.step(world,rng)
end
assert(world.planetary.no_life_years==5 and not world.planetary.outcome,
    "the natural extinction countdown was not reached")
local checkpoint=world.meta.year
-- Match the gameplay loop, which captures its RNG state after each season.
world.rng_states.biosphere=rng:get_state()
local saved={}
local function snapshot(value)
    if type(value)~="table" then return value end
    local out={}
    for k,item in pairs(value) do out[k]=snapshot(item) end
    return out
end
sys={
    save=function(path,data) saved[path]=snapshot(data); return true end,
    load=function(path) return snapshot(saved[path]) or {} end
}
assert(E.Save.save(world,"dim_outcome"))
local loaded=assert(E.Save.load("dim_outcome"))
sys=nil
local resumed=E.RNG.for_biosphere(loaded)
assert(resumed:get_state()==rng:get_state() and loaded.planetary.no_life_years==5,
    "the extinction countdown or RNG was lost on load")
for i=1,5 do
    E.Biosphere.step(world,rng)
    E.Biosphere.step(loaded,resumed)
    assert(rng:get_state()==resumed:get_state(),"different sequence after restoring the dark world")
    if i<5 then assert(not loaded.planetary.outcome,"extinction was shown too early") end
end
local outcome=assert(loaded.planetary.outcome)
assert(outcome.kind=="extinction" and outcome.year==checkpoint+5
    and outcome.year==world.planetary.outcome.year,"unexpected first outcome")
assert(outcome.stats.living_species==0 and outcome.stats.living_societies==0,
    "the extinction did not come from the simulated biosphere")
local info=view.present(E.Planetary.summary(loaded),false)
assert(info.outcome.kind=="extinction" and info.reason:find("десять лет",1,true),
    "the outcome details do not explain this ending")
assert(E.Planetary.observe(loaded),"observation unavailable")
E.Biosphere.step(loaded,resumed)
assert(loaded.meta.year==outcome.year+1 and loaded.planetary.outcome.year==outcome.year,
    "observation replaced the first planetary outcome")
print(string.format("PASS v%d seed=%d countdown=%d extinction=%d observation=%d",
    version,seed,checkpoint,outcome.year,loaded.meta.year))
