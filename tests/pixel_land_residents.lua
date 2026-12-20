-- Cached geometry test. The native A/B exercise uses real Archival saves.
local E=require "scripts.eon"
local Patch=require "pixel.patch"
local Towns=require "pixel.towns"
local writes,uploaded,last_buffer=0,0,nil
hash=function(s) return s end
buffer={VALUE_TYPE_FLOAT32=0,create=function(n) return {n=n,position={},color={}} end,
    get_stream=function(b,name) return b[name] end}
resource={set_buffer=function(_,b) writes,uploaded,last_buffer=writes+1,b.n,b end}
local function same_geometry(a,b)
    assert(a.n==b.n)
    for _,field in ipairs({"position","color"}) do
        assert(#a[field]==#b[field])
        for i,v in ipairs(a[field]) do assert(v==b[field][i]) end
    end
end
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
local grid={}
cam.stream.grid=grid
for z=-1,1 do for x=-1,1 do grid[x..":"..z]={facts={bed=bed}} end end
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
local count,initial=writes,last_buffer
verify(540)
assert(count==writes)
local part=grid["0:0"]
grid["7:7"]=part;cam.stream.revision=2
verify(540)
assert(count==writes) -- preloaded neighbours did not redraw the settlement
grid["0:0"]=nil;cam.stream.revision=3
verify(0)
assert(uploaded==3) -- eviction removes old settlement geometry before a new upload
grid["0:0"]=part;cam.stream.revision=4
verify(540)
assert(uploaded-houses==540 and writes==count+2)
same_geometry(initial,last_buffer)
local function changed_year() land.meta.year=land.meta.year+1 end
ctx.x=29;changed_year()
verify(0)
ctx.x=0;changed_year()
soc.species_id="burrower"
verify(774)
changed_year();soc.species_id="spore_fern"
verify(0)
changed_year();soc.species_id="missing"
verify(0)
changed_year();soc.species_id="burrower";water=true;region.biome="ocean"
verify(0)
local reef=writes
cam.mode="down"
verify(0)
assert(writes==reef)
cam.mode="ground";changed_year()
soc.k2_community={version=1,habitat="k2:subglacial-community-v1",site=109}
town.k2_local={version=1,habitat="k2:subglacial-community-v1",founding={region_id=109}}
verify(0)
assert(uploaded==3) -- existing dummy for a special cutaway, not a town in open water
changed_year();soc.k2_community.habitat="k2:tidal-community-v1"
town.k2_local.habitat="k2:tidal-community-v1"
verify(0)
assert(uploaded==3)
-- An ordinary forest producer with the actual plant recipe adds one
-- static outline; its houses and the orbital/ascent mesh do not move.
changed_year(); water=false; ice=0; region.biome="temperate_forest"
soc.species_id="spore_fern"; soc.k2_community=nil; town.k2_local=nil
cam.mode="down"; verify(0)
local forest_houses=last_buffer
cam.mode="ground"; verify(240)
assert(uploaded==forest_houses.n+240)
local fern_ground=last_buffer
cam.mode="up"; verify(0); same_geometry(forest_houses,last_buffer)
cam.mode="ground"; verify(240); same_geometry(fern_ground,last_buffer)

local Placement=require "pixel.resident_placement"
local open={{x=0,z=0,w=1.5,d=.8,hi=2}}
local function flat() return 2,nil,2,nil,0 end
assert(Placement.find(flat,open,0,0,0),"flat land with no canopy needs no optional tree data")
assert(not Placement.find(function() return 2,nil,2,nil,.35 end,open,0,0,0))
assert(not Placement.find(function(_,_,crown)
    if crown then return 2,true,2,nil,0,6.6 end
    return flat()
end,open,0,0,0),"do not show the figure through the foreground")
local function narrow(x,z,crown)
    if not crown and (math.abs(x)>.76 or math.abs(z+5.60)>.59) then return 2,true,2,nil,0 end
    return flat()
end
assert(Placement.find(narrow,{{x=5.5,z=-5.6,w=1.5,d=.8,hi=2}},0,0,0))
assert(not Placement.find(narrow,{{x=0,z=-.9,w=1.5,d=.8,hi=2}},0,0,0),"roof obscures the only suitable footprint")
local reads,rays=0,0
assert(not Placement.find(function(_,_,crown)
    reads=reads+1
    rays=crown and rays+1 or 0
    if crown and rays%47==0 then return 2,true,2,nil,0,20 end
    return flat()
end,open,0,0,0))
assert(reads==1024,"even many late blocked visibility probes have a fixed total budget")
print("EON FOREST RESIDENT PASS: recorded plant, unchanged house geometry/orbit, clear dry space, ice/tree/roof and late-block budget")
-- A real streamed-window shift invalidates evicted beds immediately, even
-- when the next terrain upload has not happened yet.
package.loaded.socket={gettime=function() return 0 end}
local Stream=require "pixel.stream"
local hand=Stream.new({})
local slot=0
for z=-2,2 do for x=-2,2 do
    slot=slot+1
    local k=x..":"..z
    hand.grid[k]={slot=slot,facts={bed=bed}}
    hand.slots[slot]=k
end end
hand.ready,hand.revision,hand.x=true,1,Stream.SIZE*.60
Stream.follow(hand,Stream.SIZE*.8,0,1/60)
assert(hand.cx==1 and hand.grid["-2:0"]==nil and hand.grid["0:0"]~=nil and hand.revision==6)
print("EON PIXEL LAND RESIDENTS PASS: supported land only, ordinary palette/bed cache, water/K2 and save unchanged")
