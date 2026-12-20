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

-- Exact live tall fern branch from the user's forest settlement frame.
local w=ordinary(87867631,224)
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
    assert(#plan==2 and file=="plant")
    assert(plan[1].height>plan[2].height and plan[1].y<plan[2].y)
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
    p.water=true
    assert(#Civic.resident_poses(p,w.meta.seed,town.population,left,right,x,width,bottom,h,span)==0)
    p.water=false
end
assert(E.Save.boundary_stamp(w)==stamp)
print("PASS civic: two real-species poses on the open margins, no unrecorded or water proxy, unchanged save",59,town.population)

-- Distinct terrestrial anatomy remains tied to the actual taxon.
local grazer=ordinary(104729,118)
local grazing_land=grazer.planet.map.regions[23]
local grazing_town,grazing_society=E.Civilization.region(grazer,23)
local grazing=assert(Civic.profile(grazer,grazing_land,grazing_town,grazing_society))
local animals,asset=Civic.resident_poses(grazing,grazer.meta.seed,grazing_town.population,324,637,480,916,102,340,462)
assert(#animals==2 and asset=="grazer_a" and grazing_society.species_id=="grazer")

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
