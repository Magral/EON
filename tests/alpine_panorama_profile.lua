local E=require "scripts.eon"
local O=require "scripts.observatory"
local A=require "scripts.alpine_panorama"
local world=E.WorldGen.generate(1331161550)
local wet,dry=world.planet.map.regions[14],world.planet.map.regions[15]
assert(wet.biome=="alpine" and dry.biome=="alpine")
local a=assert(A.profile(world,O.region_summary(world,14)))
local b=assert(A.profile(world,O.region_summary(world,15)))
assert(a.id==14 and b.id==15 and a.key~=b.key and a.wet>b.wet and a.sheltered and not b.sheltered)
assert(a.stream==nil and b.stream==nil and a.water==nil and b.water==nil)
assert(a.ridge=="summit" and a.terrain_sheltered and a.grade>.10)
assert(b.ridge=="saddle" and not b.terrain_sheltered and b.grade>.035 and b.grade<.16)
local neighbors=dry.neighbors
dry.neighbors={}
local lacking=assert(A.profile(world,O.region_summary(world,15)))
assert(lacking.ridge=="summit" and not lacking.grade)
dry.neighbors=neighbors
local ridge=assert(A.profile(world,O.region_summary(world,15))).ridge
world.meta.seed=world.meta.seed+991
assert(A.profile(world,O.region_summary(world,15)).ridge==ridge)
world.meta.seed=world.meta.seed-991
assert(not A.profile(world,{id=1,biome="alpine"}))
assert(not A.profile(world,{id=14,biome="forest"}))
assert(not A.profile(world,{id=999,biome="alpine"}))
local missing=wet.climate_mean_moisture
wet.climate_mean_moisture,wet.moisture=nil,nil
assert(not A.profile(world,O.region_summary(world,14)))
wet.climate_mean_moisture=missing
assert(A.profile(world,O.region_summary(world,14)).key==a.key)
print(("PASS alpine provenance: r14 wet=%.3f/r15 wet=%.3f; no water claim and wrong region/report rejected"):format(
    a.wet,b.wet))
