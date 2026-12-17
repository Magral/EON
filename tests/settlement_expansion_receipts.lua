local E=require "scripts.eon"
local T=require "scripts.civilization_turn"
local R=require "scripts.situation_rule_catalog"
local Slots=require "scripts.world_slots"
local function copy(t)
    if type(t)~="table" then return t end
    local out={} for k,v in pairs(t) do out[k]=copy(v) end; return out
end
if not sys or not sys.get_save_file then
    local files={}
    sys={get_save_file=function(_,n) return n end,
        save=function(k,w) files[k]=copy(w);return true end,load=function(k) return copy(files[k] or {}) end}
end
local function equal(a,b)
    if a==b then return true end
    if type(a)~="table" or type(b)~="table" then return false end
    for k,v in pairs(a) do if not equal(v,b[k]) then return false end end
    for k in pairs(b) do if a[k]==nil then return false end end
    return true
end
local function precisely(a,b) return math.abs(a-b)<1e-10 end
local function ordinary(w,year)
    while w.meta.year<year do
        local r=assert(T.start(w)); if r.phase=="seeking" then r=assert(T.advance(w,1)) end
        if r.phase=="choice" then
            assert(r.choice_kind=="creator"); assert(E.Creator.choose(w,r.choice_id,"observe")); E.Chronicle.collect(w)
        end
        assert(w.meta.year<=year and r.phase~="outcome")
    end
end
local function by_id(w,id)
    for _,e in ipairs(w.chronicle.entries) do if e.id==id then return e end end
end
-- The older expansion-only digests predate this optional archive field.
-- Bind every new fact to the exact known native disaster before projecting it
-- out; live climate, world stocks, legacy records and original IDs stay hashed.
local function before_disaster_impact(projected,k)
    local log=projected.planet.climate.disaster_log
    assert(#log==#k.disasters,"native disaster count changed")
    local seen={}
    for _,e in ipairs(projected.chronicle.entries) do
        if e.source=="disaster" then
            local native=assert(tonumber(e.ref),"missing disaster native ID")
            local expected=assert(k.disasters[native],"unexpected archive disaster")
            local raw=assert(log[native],"missing native disaster")
            local entry_id,year,kind,region,area=unpack(expected)
            assert(not seen[native] and raw.id==native and e.id==entry_id and raw.year==year and e.year==year
                and e.kind=="disaster" and raw.kind==kind and e.region_id==region and raw.region_ids[1]==region
                and #raw.region_ids==area and #raw.extinctions==0)
            local proof={model="eon:disaster-impact-v1",version=1,id=native,year=year,kind=kind,
                intensity=raw.severity,wild_population_loss=raw.population_loss,
                region_ids=raw.region_ids,extinctions=raw.extinctions}
            assert(equal(e.disaster_impact,proof) and equal(E.Chronicle.disaster_impact(e),proof))
            e.disaster_impact=nil
            seen[native]=true
        else
            assert(e.disaster_impact==nil,"unexpected disaster evidence on another event")
        end
    end
    for id in ipairs(k.disasters) do assert(seen[id],"missing validated archive disaster "..id) end
end
-- The pinned expansion digests predate founding evidence. Match it in
-- both logs to the original founding event, removing only the new field.
local origins={
    [1331161550]={{94,112,109,1,"grazer","grassland","pastoral"}},
    [69651375]={{92,119,40,1,"grazer","grassland","pastoral"},{101,128,50,2,"filter_feeder","ocean","aquatic"}},
    [1466206]={{93,81,75,1,"filter_feeder","ocean","aquatic"}},
}
local function before_founding_evidence(w)
    local expected=assert(origins[w.meta.seed],"no pinned founding record for this fixture")
    for _,pair in ipairs({{w.civilization.events,false},{w.chronicle.entries,true}}) do
        local seen={}
        for _,e in ipairs(pair[1]) do
            if e.society_origin then
                local match
                for _,o in ipairs(expected) do if o[2]==e.year and o[3]==e.region_id then match=o;break end end
                local id,year,region,num,species,biome,subsistence=unpack(assert(match))
                local society="civilization_"..num
                assert(not seen[id] and e.kind=="founding")
                if pair[2] then
                    assert(e.source=="civilization" and e.id==id and e.society_id==society)
                else
                    assert(e.domain=="civilization" and e.civilization_id==society)
                end
                assert(equal(e.society_origin,{version=1,year=year,region_id=region,society_id=society,
                    species_id=species,biome=biome,headcount=60,subsistence=subsistence}))
                e.society_origin=nil
                seen[id]=true
            end
        end
        for _,o in ipairs(expected) do assert(seen[o[1]],"missing founding evidence") end
    end
end

local fixtures={
    {seed=1331161550,year=142,id=120,from=109,to=110,source_biome="grassland",dest_biome="temperate_forest",
        parent="settlement_1",society="civilization_1",fit=.62,stamp="37f38253",modern="3a91cec6",rng=408753647,
        disasters={{1,1,"wildfire",61,1},{11,7,"storm",119,1},{21,22,"storm",117,1},{32,31,"wildfire",33,1},
            {49,57,"storm",101,1},{73,84,"drought",43,1},{79,90,"storm",89,1}}},
    {seed=69651375,year=159,id=133,from=50,to=66,source_biome="ocean",dest_biome="rainforest",
        parent="settlement_2",society="civilization_2",fit=.28,stamp="6ada613b",modern="64f6abd0",rng=1021554330,
        disasters={{18,19,"storm",82,1},{75,101,"heatwave",60,1},{98,126,"storm",94,1},{126,149,"storm",120,1}}},
    {seed=1466206,year=117,id=137,from=75,to=76,source_biome="ocean",dest_biome="ocean",
        parent="settlement_1",society="civilization_1",fit=1,stamp="0f6d4036",modern="67a0f581",rng=1302421922,
        disasters={{73,63,"storm",25,1},{109,90,"volcanic_winter",1,128}}},
}
for slot,k in ipairs(fixtures) do
    local world=E.WorldGen.generate(k.seed);ordinary(world,k.year-1)
    assert(not by_id(world,k.id)) -- no story before founding
    ordinary(world,k.year)
    local entry=assert(by_id(world,k.id))
    assert(entry.year==k.year and entry.region_id==k.to and entry.society_id==k.society and entry.detail=="expansion")
    assert(world.planet.map.regions[k.from].biome==k.source_biome)
    local p=assert(R.observation(entry))
    local a,b=p.actors[1],p.actors[2]
    local first,last,arrived=p.before.source,p.after.source,p.after.founded
    assert(p.channel=="society" and p.family=="settlements" and p.rule_id=="settlement_expansion" and p.society_id==k.society)
    assert(a.kind=="settlement" and b.kind=="settlement" and a.id==k.parent and a.id~=b.id)
    assert(a.region_id==k.from and b.region_id==k.to and p.site.biome==k.dest_biome and p.site.habitat==k.fit)
    assert(first.food_security==1 and arrived.population==26 and precisely(first.population-last.population,arrived.population))
    assert(last.materials==first.materials-1 and precisely(first.food-last.food,arrived.food) and arrived.food==first.food*.24)
    assert(p.costs[1].amount==1 and p.costs[1].resource=="materials" and p.costs[1].payer_id==a.id and arrived.materials==.5)
    assert(not p.alternatives and not arrived.food_security and not p.action) -- no quote, cause, or survival claim
    local raw
    for _,q in ipairs(world.civilization.events) do
        if q.year==k.year and q.kind=="settlement" and q.region_id==k.to then raw=assert(q.expansion);break end
    end
    assert(raw and raw.founded_id==b.id and raw.founded.food==arrived.food and raw.source_before.materials==first.materials)
    local storage=copy(p)
    p.site.biome="altered";first.food=-1
    assert(equal(R.observation(entry),storage) and raw.site.biome==k.dest_biome)
    local legacy=copy(entry);legacy.situation=nil
    assert(not R.observation(legacy))
    local wrong=copy(entry);wrong.detail="resettlement";assert(not R.observation(wrong))
    wrong=copy(entry);wrong.situation.after.founded.materials=1;assert(not R.observation(wrong))
    wrong=copy(entry);wrong.situation.costs[1].payer_id=b.id;assert(not R.observation(wrong))
    wrong=copy(entry);wrong.situation.actors[2].region_id=k.from;assert(not R.observation(wrong))
    wrong=copy(entry);wrong.situation.site.producers=.2;assert(not R.observation(wrong))
    local archived=assert(Slots.save(slot,world)); assert(archived)
    world=assert(Slots.load(slot));entry=assert(by_id(world,k.id))
    assert(equal(R.observation(entry),storage) and E.Chronicle.collect(world)==0)
    local projected=copy(world)
    before_founding_evidence(projected)
    local raw_count,proof_count=0,0
    for _,q in ipairs(projected.civilization.events) do if q.expansion then
        assert(q.kind=="settlement" and q.detail=="expansion" and q.year==k.year and q.region_id==k.to)
        raw_count=raw_count+1;q.expansion=nil
    end end
    for _,q in ipairs(projected.chronicle.entries) do if q.situation and q.situation.rule_id=="settlement_expansion" then
        assert(q.id==k.id);proof_count=proof_count+1;q.situation=nil
    end end
    assert(raw_count==1 and proof_count==1 and world.rng_states.biosphere==k.rng)
    if jit and jit.arch=="x64" then
        assert(E.Save.boundary_stamp(projected)==k.modern,"modern layout and validated evidence required")
    end
    before_disaster_impact(projected,k)
    if jit and jit.arch=="x64" then
        assert(E.Save.boundary_stamp(projected)==k.stamp,"unchanged legacy layout, stocks and RNG required")
    end
    for _,town in ipairs(world.civilization.settlements) do
        if town.id==b.id then town.population=town.population+4;town.food=town.food+2 end
    end
    assert(equal(R.observation(entry),storage))
    print(("EON EXPANSION RECEIPT PROVED seed=%d y%d #%d %s r%d -> %s r%d people=%d food=%.12f materials 1 spent/.5 arrived"):format(
        k.seed,k.year,k.id,a.id,k.from,b.id,k.to,arrived.population,arrived.food))
end
print("EON EXPANSION RECEIPTS PASS: 3 real worlds, original state digest, detached archival save/load, old and malformed absent")
return true
