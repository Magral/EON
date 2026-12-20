-- Simulate two natural towns. Only the invalidity checks use temporary edits.
local E=require "scripts.eon"
local Art=require "scripts.chronicle_art"
local Civic=require "scripts.civic_illustration"

local function ordinary(seed,year,founding_families)
    local w=E.WorldGen.generate(seed)
    if founding_families then w.civilization.founding_families_version=1 end
    while w.meta.year<year do
        if w.creator.pending then
            assert(E.Creator.choose(w,w.creator.pending.id,"observe"))
            E.Chronicle.collect(w)
        end
        local rng=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,rng)
        w.rng_states.biosphere=rng:get_state()
    end
    return w
end

local function verify(seed,year,id,biome)
    local w=ordinary(seed,year)
    local stamp=assert(E.Save.boundary_stamp(w))
    local region=w.planet.map.regions[id]
    local town,society=E.Civilization.region(w,id)
    local site,leading=Art.science_site(w,society)
    assert(site==region and leading==town)
    local a=assert(Civic.profile(w,region,town,society))
    local b=assert(Civic.profile(w,site,leading,society))
    assert(a.region_id==id and a.biome==biome and a.water==(biome=="ocean"))
    assert(a.connected_ground==(biome=="rainforest" or biome=="temperate_forest" or biome=="grassland"))
    assert(a.species.id==society.species_id and a.key==b.key)
    if biome=="ocean" then
        local c=assert(require("scripts.ocean_illustration").profile(w.planet.map,id))
        assert(a.marine and a.ice<.53 and c.coast>0 and w.planet.map.regions[c.coast].biome~="ocean")
        assert(a.coast>0)
        print("PASS civic: ocean and recorded non-ocean neighbour; no reefs inferred",id,c.coast)
    else
        assert(not a.marine)
    end
    assert(#a.lots>0 and #a.lots==#b.lots)
    for i,lot in ipairs(a.lots) do
        for k,v in pairs(lot) do assert(b.lots[i][k]==v) end
    end
    assert(not Civic.profile(w,region,{id=town.id},society))
    assert(not Civic.profile(w,region,town,{id=society.id}))
    assert(not Civic.profile(w,w.planet.map.regions[id+1],town,society))
    assert(not Civic.profile(w,{id=id,biome=biome},town,society))
    assert(not Civic.profile(w,nil,town,society))
    local towns=w.civilization.settlements
    towns[#towns+1]=town
    assert(not Civic.profile(w,region,town,society))
    towns[#towns]=nil
    local pop=town.population
    town.population=0
    assert(not Civic.profile(w,region,town,society))
    town.population=pop
    local extinct=society.extinct
    society.extinct=true
    assert(not Civic.profile(w,region,town,society))
    society.extinct=extinct
    assert(stamp==E.Save.boundary_stamp(w))
    print("PASS civic: same current settlement, deterministic lots, stale/empty/duplicate rejected, stamp unchanged",seed,year,id,biome)
end
verify(87867631,230,95,"rainforest")
verify(1466206,138,75,"ocean")

-- The forest case from the previous block is now the signed mobile
-- silhouette, not two decorative wild plants on an unsigned site.
local w=ordinary(87867631,224,true)
local land=w.planet.map.regions[59]
local town,society=E.Civilization.region(w,59)
local stamp=assert(E.Save.boundary_stamp(w))
local p=assert(Civic.profile(w,land,town,society))
assert(p.species.id=="spore_fern_s12" and p.species.id==society.species_id)
for _,width in ipairs({916,1148}) do
    local x,h,bottom=width*.5,340,102
    local span=math.min(width*.64,h*1.36)
    local cx=x+p.side*width*.017
    local left,right=math.huge,-math.huge
    for _,q in ipairs(p.lots) do
        local xx=cx+span*(q.x-48)/96
        local half=span*q.w*(q.row==1 and .024 or .030)*.5
        left,right=math.min(left,xx-half),math.max(right,xx+half)
    end
    local plan,file=Civic.resident_poses(p,w.meta.seed,town.population,left,right,x,width,bottom,h,span)
    assert(#plan==1 and file=="plant_mobile_frond" and p.fern_body_ratio)
    assert(require("hybrid.story_fauna").shape(p.species,w.meta.seed)=="plant")
    for _,q in ipairs(plan) do
        assert(q.x+q.width*.5<left or q.x-q.width*.5>right)
        assert(q.x-q.width*.5>=x-width*.36 and q.x+q.width*.5<=x+width*.36)
        assert(q.y>bottom and q.y+q.height<bottom+h)
    end
    assert(#Civic.resident_poses(p,w.meta.seed,1,left,right,x,width,bottom,h,span)==1)
    local actual=p.species
    p.species={id="unrecorded"}
    assert(#Civic.resident_poses(p,w.meta.seed,town.population,left,right,x,width,bottom,h,span)==0)
    p.species=actual
    local ratio=p.fern_body_ratio;p.fern_body_ratio=nil
    assert(#Civic.resident_poses(p,w.meta.seed,town.population,left,right,x,width,bottom,h,span)==0)
    p.fern_body_ratio=ratio
    p.water=true
    assert(#Civic.resident_poses(p,w.meta.seed,town.population,left,right,x,width,bottom,h,span)==0)
    p.water=false
end
assert(E.Save.boundary_stamp(w)==stamp)
print("PASS civic: one confirmed fern pose, no unrecorded or water proxy, unchanged save",59,town.population)

-- Distinct terrestrial anatomy remains tied to the actual taxon.
local grazer=ordinary(104729,118)
local grazing_land=grazer.planet.map.regions[23]
local grazing_town,grazing_society=E.Civilization.region(grazer,23)
local grazing=assert(Civic.profile(grazer,grazing_land,grazing_town,grazing_society))
local animals,asset=Civic.resident_poses(grazing,grazer.meta.seed,grazing_town.population,324,637,480,916,102,340,462)
assert(#animals==0 and not asset and grazing_society.species_id=="grazer")
assert(require("hybrid.story_fauna").shape(grazing.species,grazer.meta.seed)=="grazer_a")

-- The ordinary registered household can describe anatomy without casting a
-- recorded person or treating the old ecological fieldguide as civil art.
local nornik=ordinary(1780393,203,true)
local here=nornik.planet.map.regions[103]
local home,community=E.Civilization.region(nornik,103)
local family=nornik.civilization.figures.lines[1]
local found=assert(family.founding)
local Fauna=require "hybrid.story_fauna"
local proof=assert(E.Save.boundary_stamp(nornik))
assert(home.population==55 and community.species_id=="burrower" and found.cohort==55
    and found.region_id==here.id and found.settlement_id==home.id and found.year==203)
local function resident()
    local p=assert(Civic.profile(nornik,here,home,community))
    return Civic.resident_poses(p,nornik.meta.seed,home.population,324,637,480,916,102,340,462)
end
local people,file=resident()
assert(#people==1 and file=="burrow_upright" and people[1].height<60
    and (people[1].x<324 or people[1].x>637) and people[1].y>102)
local n=assert(Civic.profile(nornik,here,home,community))
assert(Fauna.shape(n.species,nornik.meta.seed)=="burrow")
for _,bad in ipairs({{"region_id",102},{"settlement_id","elsewhere"},{"year","203"},
    {"year",204},{"event_id",0},{"cohort",0}}) do
    local prev=found[bad[1]]
    found[bad[1]]=bad[2]
    assert(#resident()==0)
    found[bad[1]]=prev
end
local lines=nornik.civilization.figures.lines
lines[2]=family
assert(#resident()==0)
lines[2]=nil
local stamp=family.portrait_base.body
family.portrait_base.body=nil
assert(#resident()==0)
family.portrait_base.body=stamp
assert(E.Save.boundary_stamp(nornik)==proof)
print("PASS civic: exact founded nornik body in town, wild original, no proxy without evidence",here.id,home.population)


-- Engine-generated ordinary worlds are checked at the original founding.
-- A figure beside a house is an anatomy reconstruction, never a named deed.
local function observed(seed,year)
    local world=assert(require("scripts.world_slots").new_standard(seed,true,true))
    while world.meta.year<year do
        local r=E.RNG.for_biosphere(world)
        E.Biosphere.season_step(world,r);world.rng_states.biosphere=r:get_state()
        if world.creator.pending then assert(E.Creator.choose(world,world.creator.pending.id,"observe"));E.Chronicle.collect(world) end
    end
    return world
end
local function upright(seed,year,sid,site)
    local world=observed(seed,year)
    local here=world.planet.map.regions[site]
    local town,civil=E.Civilization.region(world,site)
    local sp=require("scripts.species_names").find(world,"grazer")
    local history
    for _,l in ipairs(world.civilization.figures.lines) do if l.society_id==sid then history=l end end
    assert(civil.id==sid and civil.subsistence=="pastoral" and Fauna.shape(sp,seed)=="grazer_a")
    local original=assert(E.Save.boundary_stamp(world))
    local function present()
        local p=assert(Civic.profile(world,here,town,civil))
        assert(p.connected_ground and not p.water)
        return Civic.resident_poses(p,seed,town.population,324,637,480,916,102,340,462)
    end
    local ratio,origin=Civic.grazer_settlement_ratio(world,here,town,civil,sp)
    assert(ratio==620/840 and origin==year)
    local poses,file=present()
    assert(#poses==1 and file=="grazer_upright" and poses[1].height>55 and poses[1].height<64
        and (poses[1].x<324 or poses[1].x>637) and poses[1].y>102)
    local function reject(owner,key,value)
        local old=owner[key];owner[key]=value
        assert(not Civic.grazer_settlement_ratio(world,here,town,civil,sp))
        owner[key]=old
    end
    reject(town,"population",0)
    reject(civil,"predecessor_id","old")
    reject(civil,"subsistence","aquatic")
    reject(sp,"sapient",false)
    reject(here,"biome","wetland")
    reject(history,"untraced",year)
    reject(history.founding,"year",year+1)
    reject(history.founding,"person_id","foreign")
    reject(history.founding,"settlement_id","foreign")
    reject(history.portrait_base,"body",nil)
    reject(history.portrait_base,"f","grazer_b")
    assert(not Civic.grazer_settlement_ratio(world,{id=site,biome=here.biome},town,civil,sp))
    assert(not Civic.grazer_settlement_ratio(world,world.planet.map.regions[site+1],town,civil,sp))
    assert(not Civic.grazer_settlement_ratio(world,here,town,civil,{id=sp.id}))
    local lines=world.civilization.figures.lines
    lines[#lines+1]=history
    assert(not Civic.grazer_settlement_ratio(world,here,town,civil,sp))
    lines[#lines]=nil
    local body=history.portrait_base.body;history.portrait_base.body=nil
    assert(#present()==0 and Fauna.shape(sp,seed)=="grazer_a")
    history.portrait_base.body=body
    assert(E.Save.boundary_stamp(world)==original)
    print("GRAZER SETTLEMENT PASS",seed,year,site,sid,town.id,here.biome,town.population,original)
end
upright(1047290,87,"civilization_1",93)
upright(3874973,159,"civilization_3",93)


-- Two real ordinary societies with the hump-grazer source. The root
-- taxon is shared with the long-necked variant, but the art is not.
local function hump(seed,year,id,name,chapter)
    local world=observed(seed,year)
    local soil=world.planet.map.regions[id]
    local village,people=E.Civilization.region(world,id)
    local line
    for _,l in ipairs(world.civilization.figures.lines) do if l.society_id==people.id then line=l end end
    local founder=assert(line and line.people[1])
    local recorded
    for _,e in ipairs(world.chronicle.entries) do
        if e.id==chapter and e.kind=="founding" and e.society_id==people.id and e.region_id==id then recorded=e end
    end
    assert(recorded and line.name==name and people.origin_year==year and line.founding.region_id==id
        and people.subsistence=="pastoral" and people.species_id=="grazer")
    local saved=assert(E.Save.boundary_stamp(world))
    local function present()
        local plan=assert(Civic.profile(world,soil,village,people))
        return Civic.resident_poses(plan,seed,village.population,324,637,480,916,102,340,462)
    end
    local sp=assert(require("scripts.species_names").find(world,"grazer"))
    local ratio,y=Civic.grazer_hump_settlement_ratio(world,soil,village,people,sp)
    assert(ratio and y==year and Civic.is_grazer_b(sp,seed) and Fauna.shape(sp,seed)=="grazer_b"
        and not Civic.is_grazer_a(sp,seed) and not Civic.grazer_settlement_ratio(world,soil,village,people,sp))
    local P=require "hybrid.figure_portrait"
    local EPOCH=require "scripts.figure_epoch_style"
    local likeness=assert(P.describe(line,founder))
    assert(likeness.file=="grazer_hump" and likeness.ratio>=ratio*.94 and likeness.ratio<=ratio*1.06
        and P.reconstructed_body(line,founder)=="grazer_hump")
    local pose,key=present()
    assert(#pose==1 and key=="grazer_hump" and pose[1].height>60 and pose[1].height<76)
    local function reject(owner,k,value)
        local before=owner[k];owner[k]=value
        assert(not Civic.grazer_hump_settlement_ratio(world,soil,village,people,sp))
        owner[k]=before
    end
    reject(line.portrait_base,"f","grazer_a")
    reject(line.portrait_base,"body","grazer_upright")
    reject(line.founding,"person_id","foreign")
    reject(line.founding,"region_id",id-1)
    reject(people,"predecessor_id","foreign")
    reject(sp,"sapient",false)
    local body=line.portrait_base.body;line.portrait_base.body=nil
    assert(#present()==0 and P.describe(line,founder).file=="grazer_b",
        "legacy identity stays readable but no wild substitute in a living resident scene")
    line.portrait_base.body=body
    assert(not EPOCH.resolve(world,line,founder,EPOCH.date(world,line,founder))
        and E.Save.boundary_stamp(world)==saved)
    print("GRAZER B BODY AND PANORAMA",seed,year,id,line.id,line.name,founder.name,chapter,key,saved)
end
hump(128,116,34,"Сарир",108)
hump(69651375,119,40,"Талан",92)

-- The local painting asks more than the identification card: a known
-- peaceful pose is not permission to place it over ice, on a pier, or in
-- a chapter. Advance exactly the normal timeline and keep both residents
-- and inventories unmodified by the renderer.
local function coast(seed,when,where,proof,living,open)
    local world=assert(require("scripts.world_slots").new_standard(seed,true,true))
    while world.meta.year<when do
        local r=E.RNG.for_biosphere(world);E.Biosphere.season_step(world,r);world.rng_states.biosphere=r:get_state()
        if world.creator.pending then assert(E.Creator.choose(world,world.creator.pending.id,"observe"));E.Chronicle.collect(world) end
    end
    local site=world.planet.map.regions[where]
    local town,soc=E.Civilization.region(world,where)
    local stamp=E.Save.boundary_stamp(world)
    local author
    for _,e in ipairs(world.chronicle.entries) do
        if e.id==proof then author=e;break end
    end
    assert(author and author.year==when and author.region_id==where and author.kind=="founding"
        and author.society_id==soc.id and soc.species_id==living)
    local profile=assert(Civic.profile(world,site,town,soc))
    assert(profile.marine and #profile.lots>0)
    local sp=profile.species
    assert(require("hybrid.story_fauna").shape(sp,seed)=="filter_b" and Civic.filter_settlement_ratio(world,site,town,soc,sp))
    assert((profile.swimmer_ratio==1024/396)==open)
    local hulls={{left=-112,right=112,bottom=62,top=212}}
    local pose=Civic.swimmer_pose(profile,0,0,918,340,hulls)
    if open then
        assert(pose and pose.width<190 and pose.height<78 and pose.y-pose.height*.5>=9)
        assert(math.abs(pose.x)-pose.width*.5>hulls[1].right or pose.y+pose.height*.5<hulls[1].bottom-4)
        assert(not Civic.swimmer_pose(profile,0,0,480,215,hulls),"narrow scene is not a suitable viewing window")
        assert(not Civic.swimmer_pose(profile,0,0,918,340,{{left=-500,right=500,bottom=0,top=340}}))
        local line
        for _,q in ipairs(world.civilization.figures.lines) do if q.society_id==soc.id then line=q;break end end
        local function reject(tbl,key,to)
            local old=tbl[key];tbl[key]=to
            local q=Civic.profile(world,site,town,soc)
            assert(q and not q.swimmer_ratio and not Civic.swimmer_pose(q,0,0,918,340,hulls))
            tbl[key]=old
        end
        reject(site,"climate_mean_temperature",.36)
        reject(site,"climate_mean_temperature",2)
        reject(soc,"predecessor_id","foreign")
        reject(line.founding,"settlement_id","remote")
        reject(line.portrait_base,"body","plant_mobile_frond")
        reject(line,"untraced",when)
    else
        assert(not pose and profile.ice>0,"signed cold resident remains in the card, not the painting")
    end
    assert(E.Save.boundary_stamp(world)==stamp)
    print("AQUATIC CURRENT SCENE",seed,where,when,author.id,profile.ice,open,stamp)
end
coast(1466206,81,75,93,"filter_feeder",true)
coast(15050,119,29,93,"filter_feeder",true)
coast(15050,241,113,199,"filter_feeder_s11",false)
