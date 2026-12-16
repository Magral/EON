-- Cached geometry test. The native A/B exercise uses real Archival saves.
local E=require "scripts.eon"
local Patch=require "pixel.patch"
local Towns=require "pixel.towns"
local writes,uploaded=0,0
hash=function(s) return s end
buffer={VALUE_TYPE_FLOAT32=0,create=function(n) return {n=n} end,get_stream=function() return {} end}
resource={set_buffer=function(_,b) writes,uploaded=writes+1,b.n end}
Patch.coordinates=function(ctx) return ctx.x,ctx.z end
local land=E.WorldGen.generate(1331161550)
local town={id="test-t",region_id=109,civilization_id="test-c",population=60}
local soc={id="test-c",species_id="grazer"}
land.civilization.settlements[1]=town
land.civilization.societies[1]=soc
local region=land.planet.map.regions[109]
region.biome="grassland"
local ctx={x=0,z=0}
local water,ice=false,0
local function bed(px,pz)
    if water then return 0,nil,0,{.25,.4,.5},ice end
    return 2,nil,2,{.5,.65,.32},ice
end
local cam={mode="down",x=0,z=0,stream={ready=true,ctx=ctx,revision=1}}
cam.stream.grid=setmetatable({},{__index=function() return {facts={bed=bed}} end})
local function verify(marks)
    local stamp=E.Save.boundary_stamp(land)
    Towns.step(cam,land)
    assert(cam.stream.town_resident_vertices==marks and E.Save.boundary_stamp(land)==stamp)
end
verify(0)
local houses=uploaded
cam.mode="ground"
verify(540)
assert(uploaded-houses==540)
local count=writes
verify(540)
assert(count==writes)
ctx.x=29;cam.stream.revision=2
verify(0)
ctx.x=0;cam.stream.revision=3
soc.species_id="burrower"
verify(774)
cam.stream.revision=4;soc.species_id="spore_fern"
verify(0)
cam.stream.revision=5;soc.species_id="missing"
verify(0)
cam.stream.revision=6;soc.species_id="burrower";water=true;region.biome="ocean"
verify(0)
local reef=writes
cam.mode="down"
verify(0)
assert(writes==reef)
cam.mode="ground";cam.stream.revision=7
soc.k2_community={version=1,habitat="k2:subglacial-community-v1",site=109}
town.k2_local={version=1,habitat="k2:subglacial-community-v1",founding={region_id=109}}
verify(0)
assert(uploaded==3) -- existing dummy for a special cutaway, not a town in open water
cam.stream.revision=8;soc.k2_community.habitat="k2:tidal-community-v1"
town.k2_local.habitat="k2:tidal-community-v1"
verify(0)
assert(uploaded==3)
print("EON PIXEL LAND RESIDENTS PASS: supported land only, ordinary palette/bed cache, water/K2 and save unchanged")
