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

-- Only the drawing reads the recorded drought, never a lookalike label.
local old_type,old_disturbance=dry.disaster_type,dry.disturbance
local baseline=assert(A.profile(world,O.region_summary(world,15)))
assert(baseline.drought_band==0)
local function no_draw_changes(w,site)
    local before=assert(E.Save.boundary_stamp(w))
    local value=A.profile(w,site)
    assert(before==E.Save.boundary_stamp(w))
    return value
end
dry.disaster_type,dry.disturbance="drought",.24
local trace=assert(no_draw_changes(world,O.region_summary(world,15)))
assert(trace.drought_band==6 and trace.ridge==baseline.ridge and trace.key==baseline.key)
assert(trace.frost==baseline.frost and trace.wet==baseline.wet and not trace.water)
assert(assert(A.profile(world,O.region_summary(world,14))).drought_band==0)
dry.disturbance=.04
assert(assert(no_draw_changes(world,O.region_summary(world,15))).drought_band==1)
dry.disturbance=.01
assert(assert(no_draw_changes(world,O.region_summary(world,15))).drought_band==0)
dry.disturbance=nil
assert(assert(no_draw_changes(world,O.region_summary(world,15))).drought_band==0)
dry.disaster_type,dry.disturbance="unexpected",.24
assert(assert(no_draw_changes(world,{id=15,biome="alpine",disaster_type="drought",disturbance=.24})).drought_band==0)
for _,kind in ipairs({"wildfire","flood"}) do
    dry.disaster_type=kind
    assert(not no_draw_changes(world,O.region_summary(world,15)))
end
dry.disaster_type,dry.disturbance=old_type,old_disturbance
assert(A.profile(world,dry).drought_band==baseline.drought_band)
print("PASS alpine material: drought bands 6/1/0, other recorded damage stays legacy, missing/unknown adds no trace")
