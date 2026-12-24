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
verify(0) -- unsigned residents do not borrow the wild quadruped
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
-- A forest producer without a documented local founding body is not
-- a resident. Keep its actual architecture; do not borrow its wild plant.
changed_year(); water=false; ice=0; region.biome="temperate_forest"
soc.species_id="spore_fern"; soc.k2_community=nil; town.k2_local=nil
cam.mode="down"; verify(0)
local forest_houses=last_buffer
cam.mode="ground"; verify(0)
same_geometry(forest_houses,last_buffer)
cam.mode="up"; verify(0); same_geometry(forest_houses,last_buffer)
cam.mode="ground"; verify(0); same_geometry(forest_houses,last_buffer)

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
print("EON FOREST RESIDENT PASS: no unsigned wild proxy, unchanged house geometry/orbit, clear dry space, ice/tree/roof and late-block budget")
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

-- Record *why* zero modules were possible, not a second climate threshold.
-- Fixed bed profiles here are in addition to the native ordinary-world walk.
do
    local W=E.WorldGen.generate(15050)
    local clim=W.planet.climate
    local site=W.planet.map.regions[113]
    site.biome="ocean"
    local city={id="marine-display",region_id=113,civilization_id="marine-d",population=60}
    W.civilization.settlements[1]=city
    W.civilization.societies[1]={id="marine-d",species_id="filter_feeder"}
    local y,z=1,0
    local function wet()
        return y,nil,y,nil,z
    end
    local window={ready=true,ctx={x=0,z=0},revision=1,site_world=W,
        site_year=W.meta.year,site_season=clim.current_season_index,grid={["0:0"]={facts={bed=wet}}}}
    local camera={mode="ground",x=0,z=0,stream=window}
    local function refresh(revision)
        window.town_world=nil -- test-only invalidation of the old floor measurement
        window.revision=revision
        Towns.step(camera,W)
    end
    y,z=0,.55
    local stamp=E.Save.boundary_stamp(W)
    refresh(1)
    assert(uploaded==3 and Towns.ice_blocked(camera,W,113)==city.id)
    assert(not Towns.ice_blocked(camera,W,114))
    camera.x=29;assert(not Towns.ice_blocked(camera,W,113));camera.x=0
    camera.mode="up";assert(not Towns.ice_blocked(camera,W,113));camera.mode="ground"
    window.ready=false;assert(not Towns.ice_blocked(camera,W,113));window.ready=true
    window.revision=2;assert(not Towns.ice_blocked(camera,W,113))
    local season=clim.current_season_index
    clim.current_season_index=season%4+1;refresh(2)
    assert(not Towns.ice_blocked(camera,W,113))
    clim.current_season_index=season
    W.meta.year=W.meta.year+1;refresh(3)
    assert(not Towns.ice_blocked(camera,W,113));W.meta.year=W.meta.year-1
    z=0;refresh(4)
    assert(uploaded>3 and not Towns.ice_blocked(camera,W,113))
    y=2;refresh(5)
    assert(not Towns.ice_blocked(camera,W,113))
    y,z=0,.55
    window.grid["0:0"]=nil;refresh(6)
    assert(not Towns.ice_blocked(camera,W,113))
    window.grid["0:0"]={facts={bed=wet}}
    W.civilization.settlements[2]={id="another-probe",region_id=113,civilization_id="marine-d",population=60}
    refresh(7)
    assert(not Towns.ice_blocked(camera,W,113),"an ambiguous location is not proof")
    W.civilization.settlements[2]=nil;refresh(8)
    assert(Towns.ice_blocked(camera,W,113)==city.id)
    assert(E.Save.boundary_stamp(W)==stamp)
    print("EON PIXEL MARINE ICE NOTE PASS: cold/visible/land/unloaded/ambiguous, view/range/season/year and no save mutation")
end

-- Real registered lineage on a deterministic flat test bed. Exact ordinary
-- terrain and scale are checked independently by the bundled-engine A/B.
local WorldSlots=require "scripts.world_slots"
local Civic=require "scripts.civic_illustration"
local Observe=require "pixel.observations"
local Fauna=require "hybrid.story_fauna"
local function founded(seed,year,id)
    local w=assert(WorldSlots.new_standard(seed,true,true))
    while w.meta.year<year do
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
    end
    local site=w.planet.map.regions[id]
    local t,s=E.Civilization.region(w,id)
    assert(t and s and s.species_id=="burrower" and Civic.nornik_settlement_ratio(w,site,t,s))
    local xx,yy,zz=Observe.xyz(w.planet.map,site)
    Patch.coordinates=function(_,x,y,z)
        if x==xx and y==yy and z==zz then return 0,0 end
    end
    local f0=E.Save.boundary_stamp(w)
    local live={x=0,z=0,mode="down",stream={ready=true,revision=1,ctx={},grid=grid}}
    Towns.step(live,w)
    assert(live.stream.town_resident_vertices==0)
    local foundations=last_buffer
    live.mode="ground";Towns.step(live,w)
    local combined=last_buffer
    local resident_vertices=18+3*(287+119+62) -- footprint, colored front/back, pigment landmarks
    assert(live.stream.town_resident_vertices==resident_vertices and combined.n-foundations.n==resident_vertices)
    local writes_before=writes
    Towns.step(live,w)
    assert(writes==writes_before,"a static relief must not rebuild when its source is unchanged")
    for i,v in ipairs(foundations.position) do assert(combined.position[i]==v) end
    for i,v in ipairs(foundations.color) do assert(combined.color[i]==v) end
    local lo,hi,d={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge},{}
    for i=foundations.n*3+1,#combined.position do
        local k=(i-1)%3+1
        lo[k],hi[k]=math.min(lo[k],combined.position[i]),math.max(hi[k],combined.position[i])
    end
    -- A placed 3D form makes appreciable extent in all axes; the upright
    -- anatomical profile has greater height than depth or footprint width.
    assert(hi[2]-lo[2]>2 and hi[1]-lo[1]>1.4 and hi[3]-lo[3]>.70)
    local court=site.biome=="grassland" and s.technology and s.technology.era==0
    assert(lo[2]>=2 and hi[2]<(court and 4.9 or 4.3))
    assert(E.Save.boundary_stamp(w)==f0)
    local sp
    for _,v in ipairs(w.planet.biosphere.species) do if v.id=="burrower" then sp=v;break end end
    assert(sp and Fauna.shape(sp,seed)=="burrow")
    local line
    for _,l in ipairs(w.civilization.figures.lines) do if l.society_id==s.id then line=l;break end end
    assert(line and line.founding)
    local function invalid(table,key,bad)
        local before=table[key]
        table[key]=bad
        live.stream.town_world=nil -- independent render cache, not a game turn
        Towns.step(live,w)
        assert(live.stream.town_resident_vertices==0)
        same_geometry(foundations,last_buffer)
        table[key]=before
    end
    invalid(line.portrait_base,"body",false)
    invalid(line.founding,"region_id",id-1)
    invalid(line.founding,"settlement_id","wrong_site")
    invalid(s,"predecessor_id","older")
    invalid(sp,"extinct",true)
    assert(E.Save.boundary_stamp(w)==f0)
    print("EON NOR SOURCE ANATOMY BUFFER",seed,year,id,t.id,line.founding.event_id,resident_vertices,f0)
end
founded(1780393,203,103)
founded(3874973,139,101)
assert(Placement.find(flat,open,0,0,0,true),"compact upright clear public margin")
assert(not Placement.find(function() return 2,nil,2,nil,.35 end,open,0,0,0,true),
    "no compact upright form on ice")
local biped_reads=0
assert(not Placement.find(function(_,_,crown)
    biped_reads=biped_reads+1
    if crown then return 2,true,2,nil,15 end
    return flat()
end,open,0,0,0,true),"no compact upright form behind a continuous canopy")
assert(biped_reads<=1024,"same extra-bed budget for upright placement")
print("EON NOR VOXEL PASS: unsigned, wrong site, old lineage, extinct, ice, dense canopy, true volume and capped visibility")

-- Both native grazer_a founding states use one scenic reconstruction on
-- their actual land. Inject only the streamed geometry's flat test surface.
-- No injected identity, pose occupation, movement, or new settlement facts.
local function local_grazer(seed,year,event)
    local w=assert(WorldSlots.new_standard(seed,true,true))
    while w.meta.year<year do
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
    end
    local site=w.planet.map.regions[93]
    local t,s=E.Civilization.region(w,93)
    assert(t and s and s.species_id=="grazer" and site.biome=="grassland")
    local sp
    for _,v in ipairs(w.planet.biosphere.species) do if v.id=="grazer" then sp=v;break end end
    assert(sp and Fauna.shape(sp,seed)=="grazer_a" and Civic.grazer_settlement_ratio(w,site,t,s,sp))
    local xx,yy,zz=Observe.xyz(w.planet.map,site)
    Patch.coordinates=function(_,x,y,z)
        if x==xx and y==yy and z==zz then return 0,0 end
    end
    local f0=E.Save.boundary_stamp(w)
    local live={x=0,z=0,mode="down",stream={ready=true,revision=1,ctx={},grid=grid}}
    Towns.step(live,w)
    assert(live.stream.town_resident_vertices==0)
    local foundations=last_buffer
    live.mode="ground";Towns.step(live,w)
    local combined=last_buffer
    local n=live.stream.town_resident_vertices
    assert(n>820 and n<=1000 and combined.n-foundations.n==n,"one small, real-volume scene mark")
    for i,v in ipairs(foundations.position) do assert(combined.position[i]==v) end
    for i,v in ipairs(foundations.color) do assert(combined.color[i]==v) end
    local lo,hi={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}
    for i=foundations.n*3+1,#combined.position do
        local k=(i-1)%3+1
        lo[k],hi[k]=math.min(lo[k],combined.position[i]),math.max(hi[k],combined.position[i])
    end
    assert(hi[2]-lo[2]>2.5 and hi[1]-lo[1]>1.45 and hi[3]-lo[3]>.85)
    assert(lo[2]>=2 and hi[2]<4.90,"the footprint is grounded; crest no taller than the main roofs")
    live.mode="up";Towns.step(live,w);same_geometry(foundations,last_buffer)
    live.mode="ground";Towns.step(live,w);same_geometry(combined,last_buffer)
    local line
    for _,l in ipairs(w.civilization.figures.lines) do if l.society_id==s.id then line=l;break end end
    assert(line and line.founding.year==year and line.founding.region_id==93)
    local chapter
    for _,e in ipairs(w.chronicle.entries) do
        if e.id==event then chapter=e;break end
    end
    assert(chapter and chapter.source=="civilization" and chapter.kind=="founding"
        and chapter.year==year and chapter.region_id==93 and chapter.society_id==s.id)
    -- The genealogy's event ID is a separate journal, not the chapter ID.
    local function invalid(table,key,bad)
        local before=table[key]
        table[key]=bad
        live.stream.town_world=nil -- independent render cache, not a game turn
        Towns.step(live,w)
        assert(live.stream.town_resident_vertices==0,"unsigned grazer_a must not show the wild proxy")
        same_geometry(foundations,last_buffer)
        table[key]=before
    end
    invalid(line.portrait_base,"body",false)
    invalid(line.founding,"region_id",92)
    invalid(line.founding,"settlement_id","wrong_site")
    invalid(s,"predecessor_id","older")
    invalid(sp,"sapient",false)
    assert(E.Save.boundary_stamp(w)==f0)
    print("EON GRAZER NATIVE ANATOMY BUFFER",seed,year,93,t.id,event,n,f0)
end
local_grazer(1047290,87,77)
local_grazer(3874973,159,207)
assert(Placement.find(flat,open,0,0,0,"grazer"))
assert(not Placement.find(function() return 0,nil,0,nil,0 end,open,0,0,0,"grazer"),"no standing grazer in water")
assert(not Placement.find(function() return 2,nil,2,nil,.35 end,open,0,0,0,"grazer"),"no standing grazer on ice")
local grazer_reads,grazer_rays=0,0
assert(not Placement.find(function(_,_,crown)
    grazer_reads=grazer_reads+1
    grazer_rays=crown and grazer_rays+1 or 0
    if crown and grazer_rays%47==0 then return 2,true,2,nil,0,20 end
    return flat()
end,open,0,0,0,"grazer"))
assert(grazer_reads==1024,"tall form search has the same hard read budget")
print("EON GRAZER VOXEL PASS: actual distinct founders, legacy grazer_b unchanged, no unsigned proxy, grounded silhouette, fixed bed budget")

-- Actual root and split lineages, without invented breeding, climates or
-- founding records. The test bed is flat so the engine's plot and mesh
-- invariants are separate from the native view's real rainforest/forest.
local function local_fern(seed,year,id,name)
    local w=assert(WorldSlots.new_standard(seed,true,true))
    while w.meta.year<year do
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
    end
    local site=w.planet.map.regions[id]
    local t,s=E.Civilization.region(w,id)
    local f0=E.Save.boundary_stamp(w)
    local sp
    for _,v in ipairs(w.planet.biosphere.species) do if v.id==name then sp=v;break end end
    assert(t and s and s.species_id==name and sp and Fauna.shape(sp,seed)=="plant")
    local ratio,civic_year=assert(Civic.fern_settlement_ratio(w,site,t,s,sp))
    assert(math.abs(ratio-720/760)<1e-10 and civic_year==year)
    local xx,yy,zz=Observe.xyz(w.planet.map,site)
    Patch.coordinates=function(_,x,y,z)
        if x==xx and y==yy and z==zz then return 0,0 end
    end
    local function plan()
        local p=assert(Civic.profile(w,site,t,s))
        return Civic.resident_poses(p,seed,t.population,-96,96,0,850,12,270,480)
    end
    local poses,file=plan()
    assert(#poses==1 and file=="plant_mobile_frond" and poses[1].height>57)
    assert(Fauna.shape(sp,seed)=="plant","ecological artwork unchanged")
    local live={x=0,z=0,mode="down",stream={ready=true,revision=1,ctx={},grid=grid}}
    Towns.step(live,w)
    local foundations=last_buffer
    live.mode="ground";Towns.step(live,w)
    local mesh=last_buffer
    local n=live.stream.town_resident_vertices
    assert(n>=450 and n<=1000 and mesh.n-foundations.n==n)
    for i,v in ipairs(foundations.position) do assert(mesh.position[i]==v) end
    for i,v in ipairs(foundations.color) do assert(mesh.color[i]==v) end
    local lo,hi={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}
    for i=foundations.n*3+1,#mesh.position do
        local k=(i-1)%3+1
        lo[k],hi[k]=math.min(lo[k],mesh.position[i]),math.max(hi[k],mesh.position[i])
    end
    assert(hi[2]-lo[2]>2.5 and hi[1]-lo[1]>2.5 and hi[3]-lo[3]>.80 and lo[2]>=2 and hi[2]<4.8)
    local own
    for _,l in ipairs(w.civilization.figures.lines) do if l.society_id==s.id then own=l;break end end
    assert(own and own.founding.region_id==id)
    assert(live.stream.town_resident_vertices>0);live.mode="up";Towns.step(live,w);same_geometry(foundations,last_buffer)
    live.mode="ground";Towns.step(live,w);same_geometry(mesh,last_buffer)
    local function invalid(table,key,bad)
        local before=table[key]
        table[key]=bad
        live.stream.town_world=nil -- renderer cache only
        Towns.step(live,w)
        assert(live.stream.town_resident_vertices==0 and #plan()==0 and not Civic.fern_settlement_ratio(w,site,t,s,sp))
        same_geometry(foundations,last_buffer)
        table[key]=before
    end
    invalid(own.portrait_base,"body",false)
    invalid(own.founding,"region_id",id-1)
    invalid(own.founding,"year",year+1)
    invalid(own,"species_id",name=="spore_fern" and "spore_fern_s12" or "spore_fern")
    invalid(s,"predecessor_id","foreign")
    invalid(sp,"sapient",false)
    assert(E.Save.boundary_stamp(w)==f0)
    print("EON FERN LAND AND PANORAMA",seed,year,id,name,own.founding.event_id,n,f0)
end
local_fern(87867631,116,95,"spore_fern")
local_fern(87867631,222,59,"spore_fern_s12")
local freads=0
assert(not Placement.find(function(_,_,crown)
    freads=freads+1 end,open,0,0,0,"fern"))
assert(freads<=1024,"bounded fern visibility search")

-- The broad-backed standing grazer is deliberately not the tall-necked
-- one or the old four-legged proxy. Real save data, deterministic dry
-- test bed; ordinary real-engine comparisons cover the actual landscape.
local function local_grazer_hump(seed,year,id,name,event)
    local w=assert(WorldSlots.new_standard(seed,true,true))
    while w.meta.year<year do
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
    end
    local site=w.planet.map.regions[id]
    local t,s=E.Civilization.region(w,id)
    local sp
    for _,v in ipairs(w.planet.biosphere.species) do if v.id=="grazer" then sp=v;break end end
    assert(t and s and s.species_id=="grazer" and sp and site.biome=="grassland")
    assert(Fauna.shape(sp,seed)=="grazer_b" and not Civic.is_grazer_a(sp,seed))
    local ratio,civic_year=assert(Civic.grazer_hump_settlement_ratio(w,site,t,s,sp))
    assert(math.abs(ratio-.8)<1e-10 and civic_year==year)
    local chapter,line
    for _,e in ipairs(w.chronicle.entries) do if e.id==event then chapter=e;break end end
    for _,l in ipairs(w.civilization.figures.lines) do if l.society_id==s.id then line=l;break end end
    assert(chapter and chapter.source=="civilization" and chapter.kind=="founding"
        and chapter.year==year and chapter.region_id==id and chapter.society_id==s.id)
    assert(line and line.founding.region_id==id and line.portrait_base.body=="grazer_hump")
    local xx,yy,zz=Observe.xyz(w.planet.map,site)
    Patch.coordinates=function(_,x,y,z)
        if x==xx and y==yy and z==zz then return 0,0 end
    end
    local f0=E.Save.boundary_stamp(w)
    local live={x=0,z=0,mode="down",stream={ready=true,revision=1,ctx={},grid=grid}}
    Towns.step(live,w)
    assert(live.stream.town_resident_vertices==0)
    local foundations=last_buffer
    live.mode="ground";Towns.step(live,w)
    local mesh=last_buffer
    local n=live.stream.town_resident_vertices
    assert(n>=600 and n<=1000 and mesh.n-foundations.n==n,"one small, true-depth figure plus shadow")
    for i,v in ipairs(foundations.position) do assert(mesh.position[i]==v) end
    for i,v in ipairs(foundations.color) do assert(mesh.color[i]==v) end
    local lo,hi={math.huge,math.huge,math.huge},{-math.huge,-math.huge,-math.huge}
    for i=foundations.n*3+1,#mesh.position do
        local k=(i-1)%3+1
        lo[k],hi[k]=math.min(lo[k],mesh.position[i]),math.max(hi[k],mesh.position[i])
    end
    assert(hi[2]-lo[2]>2.5 and hi[1]-lo[1]>1.65 and hi[3]-lo[3]>.95)
    assert(lo[2]>=2 and hi[2]<4.9,"grounded feet and a broad hump, not another roof")
    live.mode="up";Towns.step(live,w);same_geometry(foundations,last_buffer)
    live.mode="ground";Towns.step(live,w);same_geometry(mesh,last_buffer)
    local function invalid(table,key,bad)
        local before=table[key]
        table[key]=bad
        live.stream.town_world=nil -- renderer cache only
        Towns.step(live,w)
        assert(live.stream.town_resident_vertices==0 and not Civic.grazer_hump_settlement_ratio(w,site,t,s,sp))
        same_geometry(foundations,last_buffer)
        table[key]=before
    end
    invalid(line.portrait_base,"body","grazer_upright")
    invalid(line.founding,"region_id",id-1)
    invalid(line.founding,"year",year+1)
    invalid(line.founding,"settlement_id","wrong_site")
    invalid(s,"predecessor_id","foreign")
    invalid(sp,"sapient",false)
    assert(E.Save.boundary_stamp(w)==f0)
    print("EON HUMP LAND",seed,year,id,name,line.founding.event_id,n,f0)
end
local_grazer_hump(128,116,34,"Sarir",108)
local_grazer_hump(69651375,119,40,"Talan",92)
assert(Placement.find(flat,open,0,0,0,"hump"))
assert(not Placement.find(function() return 0,nil,0,nil,0 end,open,0,0,0,"hump"))
assert(not Placement.find(function() return 2,nil,2,nil,.35 end,open,0,0,0,"hump"))
local hreads=0
assert(not Placement.find(function(_,_,crown)
    hreads=hreads+1
    if crown then return 2,true,2,nil,0,20 end
    return flat()
end,open,0,0,0,"hump"))
assert(hreads<=1024,"visible clear land search remains capped")
