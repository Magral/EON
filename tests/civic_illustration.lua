-- Simulate two natural towns. Only the invalidity checks use temporary edits.
local E=require "scripts.eon"
local Art=require "scripts.chronicle_art"
local Civic=require "scripts.civic_illustration"

local function verify(seed,year,id,biome)
    local w=E.WorldGen.generate(seed)
    while w.meta.year<year do
        if w.creator.pending then
            assert(E.Creator.choose(w,w.creator.pending.id,"observe"))
            E.Chronicle.collect(w)
        end
        local rng=E.RNG.for_biosphere(w)
        E.Biosphere.season_step(w,rng)
        w.rng_states.biosphere=rng:get_state()
    end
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
