local E=require "scripts.eon"

local expected_schools={
    [147]={entry=101,id="settlement_1",region=95,society="civilization_1",field="information",work=.033694849602282},
    [162]={entry=107,id="settlement_2",region=111,society="civilization_1",field="information",work=.036866357974764},
    [207]={entry=157,id="settlement_4",region=44,society="civilization_2",field="biology",work=.033903867870072},
}
local institution_keys={settlement=true,from=true,to=true,paid=true,field=true,work=true}

local function shallow(source)
    local result={}
    for k,v in pairs(source) do result[k]=v end
    return result
end

-- This exact legacy fixture predates archived institution evidence. Validate
-- the additions on the actual saved logs, then copy only those records.
local function before_institution_evidence(log)
    local projection,seen=shallow(log),{}
    for index,e in ipairs(log) do
        local i=e.institution
        if i then
            local known=assert(expected_schools[e.year],"unexpected institution evidence in shadow fixture")
            assert(not seen[e.year] and e.domain=="science" and e.kind=="school")
            assert(e.region_id==known.region and e.civilization_id==known.society and i.settlement==known.id)
            assert(i.from==0 and i.to==1 and i.paid==.8 and i.field==known.field and math.abs(i.work-known.work)<1e-10)
            for k in pairs(i) do assert(institution_keys[k],"unexpected institution field: "..tostring(k)) end
            seen[e.year]=true
            local older=shallow(e)
            older.institution=nil
            projection[index]=older
        end
    end
    for year in pairs(expected_schools) do assert(seen[year],"save lost institution evidence in "..year) end
    return projection
end

local function equal(a,b,path)
    if a==b then return end
    assert(type(a)=="table" and type(b)=="table",path)
    for k,v in pairs(a) do equal(v,b[k],path.."."..k) end
    for k in pairs(b) do assert(a[k]~=nil,path.."."..k) end
end
-- Verify each native disaster against the exact archive row in this fixture.
-- Only the new field is removed for the original complete-save digest.
local expected_disasters={
    [1]={11,18,"storm",90}, [2]={13,19,"storm",123},
    [3]={25,32,"storm",122}, [4]={41,57,"wildfire",77},
    [5]={96,141,"heatwave",67}, [6]={124,177,"storm",85},
    [7]={128,181,"heatwave",52}, [8]={141,191,"wildfire",76},
    [9]={144,200,"storm",29}, [10]={147,201,"storm",89},
    [11]={168,218,"storm",121},
}
local function before_disaster_impact(entries,disaster_log)
    local projection,seen,raw=shallow(entries),{},{}
    assert(#disaster_log==#expected_disasters)
    for _,d in ipairs(disaster_log) do
        local k=assert(expected_disasters[d.id],"unexpected native disaster")
        assert(not raw[d.id] and d.year==k[2] and d.kind==k[3])
        equal(d.region_ids,{k[4]},"disaster.raw.regions."..d.id)
        equal(d.extinctions,{},"disaster.raw.extinctions."..d.id)
        raw[d.id]=d
    end
    for index,e in ipairs(entries) do
        if e.source=="disaster" then
            local id=assert(tonumber(e.ref),"missing native disaster reference")
            local d=assert(raw[id],"archive disaster without native record")
            local k=expected_disasters[id]
            assert(not seen[id] and e.id==k[1] and e.year==k[2] and e.kind=="disaster" and e.region_id==k[4])
            local impact={model="eon:disaster-impact-v1",version=1,id=id,year=d.year,kind=d.kind,
                intensity=d.severity,wild_population_loss=d.population_loss,region_ids=d.region_ids,extinctions=d.extinctions}
            equal(e.disaster_impact,impact,"disaster.archive."..id)
            equal(E.Chronicle.disaster_impact(e),impact,"disaster.read."..id)
            seen[id]=true
            projection[index]=shallow(e)
            projection[index].disaster_impact=nil
        else
            assert(e.disaster_impact==nil,"disaster evidence on an unrelated archive row")
        end
    end
    for id in pairs(expected_disasters) do assert(seen[id],"missing verified disaster "..id) end
    return projection
end

-- These are the exact four normal growth expansions in the 223-year
-- fixture. Keep all older historical hashes without discarding any other data.
local expanded={
    [146]={99,1,95,2,111,1,"temperate_forest",.95,50.601365868946395,111.36623092971082,3.185007826562785,4.2468420897857939},
    [160]={106,1,95,3,94,1,"alpine",.35,17.941683690756975,110.4780321678935,3.1707535463291969,4.9043145261203325},
    [176]={123,1,95,5,79,1,"alpine",.35,16.05358135859279,110.95323404792568,3.1829189162969889,5.2181471556019847},
    [208]={160,4,44,6,60,2,"alpine",.35,70.047685132654408,111.11898339346156,3.184911698533063,2.8491634097253513},
}
local function before_expansion_receipts(civ,entries)
    local c,records,local_proof=shallow(civ),shallow(civ.events),{}
    c.events=records
    for i,e in ipairs(civ.events) do if e.expansion then
        local x,k=e.expansion,assert(expanded[e.year],"unexpected expansion witness")
        local parent,new,society="settlement_"..k[2],"settlement_"..k[4],"civilization_"..k[6]
        assert(e.domain=="civilization" and e.kind=="settlement" and e.detail=="expansion"
            and e.civilization_id==society and e.region_id==k[5] and not local_proof[e.year])
        local b=x.source_before
        assert(math.abs(b.population-k[10])<1e-10 and math.abs(b.food-k[11])<1e-10
            and math.abs(b.materials-k[12])<1e-10 and math.abs(x.site.producers-k[9])<1e-10)
        local z={population=b.population-26,food=b.food-b.food*.24,materials=b.materials-1}
        local first={population=b.population,food=b.food,materials=b.materials,food_security=1}
        local new_stock={population=26,food=b.food*.24,materials=.5}
        local actual_site={biome=k[7],habitat=k[8],producers=x.site.producers,pollution=0,disturbance=0}
        equal(x,{parent_id=parent,parent_region_id=k[3],founded_id=new,site=actual_site,
            source_before=first,source_after=z,founded=new_stock},"expansion.raw."..e.year)
        local_proof[e.year]={family="settlements",rule_id="settlement_expansion",society_id=society,
            model="eon:autonomous-situation-v1",channel="society",year=e.year,kind="settlement",
            actors={{kind="settlement",id=parent,region_id=k[3]},{kind="settlement",id=new,region_id=k[5]}},
            before={source=first},after={source=z,founded=new_stock},site=actual_site,
            costs={{resource="materials",amount=1,payer_id=parent}}}
        records[i]=shallow(e);records[i].expansion=nil
    end end
    local projection,seen=shallow(entries),{}
    for i,e in ipairs(entries) do
        if e.situation and e.situation.rule_id=="settlement_expansion" then
            local proof=assert(local_proof[e.year],"Chronicle claimed an expansion with no actual posting")
            local k=expanded[e.year]
            assert(not seen[e.year] and e.id==k[1] and e.source=="civilization" and e.region_id==k[5]
                and e.society_id==proof.society_id and e.kind==proof.kind and e.detail=="expansion")
            equal(e.situation,proof,"expansion.archive."..e.year)
            seen[e.year]=true;projection[i]=shallow(e);projection[i].situation=nil
        end
    end
    for year in pairs(expanded) do
        assert(local_proof[year] and seen[year],"missing native expansion in "..year)
    end
    return c,projection
end

-- New receipts are immutable, additive Chronicle facts. Exclude exactly
-- those validated fields to preserve the strict pre-receipt save fixture.
local function before_autonomous_receipts(log)
    local projection,seen=shallow(log),{}
    for index,e in ipairs(log) do
        if e.source=="civilization" and e.kind=="school" then
            local known=assert(expected_schools[e.year],"unexpected Chronicle school")
            assert(not seen[e.year] and e.id==known.entry and e.region_id==known.region and e.society_id==known.society)
            local proof=assert(e.situation,"missing school receipt")
            assert(math.abs(proof.after.work-known.work)<1e-10)
            equal(proof,{model="eon:autonomous-situation-v1",channel="society",family="knowledge",
                rule_id="education_institution",year=e.year,kind="school",
                actors={{kind="settlement",id=known.id,region_id=known.region},{kind="society",id=known.society}},
                before={institution_level=0},after={institution_level=1,field=known.field,work=proof.after.work},
                costs={{resource="materials",amount=.8,payer_id=known.id}}},"receipt."..e.year)
            seen[e.year]=true
            local older=shallow(e)
            older.situation=nil
            projection[index]=older
        else
            assert(e.situation==nil,"unexpected autonomous receipt: "..e.source.."/"..e.kind)
        end
    end
    for year in pairs(expected_schools) do assert(seen[year],"save dropped Chronicle school receipt in "..year) end
    return projection
end

-- The directed transfer stores only the debit/credit witnessed at post time.
-- Require the complete fixture, then remove that one field for the old hash.
local function before_trade_postings(c)
    local civ=shallow(c)
    local p=shallow(c.politics)
    civ.politics=p
    local routes=p.trade_routes
    assert(#routes==1 and routes[1].year==222)
    local r=shallow(routes[1])
    assert(r.from=="settlement_6" and r.to=="settlement_7" and r.materials==0 and math.abs(r.food-.25633825406815)<1e-10)
    local b=r.postings.food
    assert(math.abs(b.from_before-1.506338254068147)<1e-10 and math.abs(b.to_after-.556338254068147)<1e-10)
    equal(r.postings,{food={from=r.from,to=r.to,from_region=60,to_region=59,
        from_before=b.from_before,from_after=1.25,to_before=.3,to_after=b.to_after}},"postings")
    p.trade_routes=shallow(routes)
    p.trade_routes[1]=r
    r.postings=nil
    return civ
end

-- Compare the native and archived founding facts to exact reference rows.
-- The old complete-save hashes below must still hold after removing only
-- this one explicitly validated additive field from each of the two logs.
local expected_origins={
    [116]={74,95,"civilization_1","spore_fern","rainforest"},
    [175]={117,44,"civilization_2","spore_fern_s10","temperate_forest"},
    [222]={175,59,"civilization_3","spore_fern_s12","temperate_forest"},
}
local function before_society_origins(log,archive)
    local projection,seen=shallow(log),{}
    for index,e in ipairs(log) do
        if e.society_origin then
            local known=assert(expected_origins[e.year],"unexpected founding evidence")
            assert(not seen[e.year] and e.kind=="founding" and e.region_id==known[2])
            if archive then
                assert(e.source=="civilization" and e.id==known[1] and e.society_id==known[3])
            else
                assert(e.domain=="civilization" and e.civilization_id==known[3])
            end
            equal(e.society_origin,{version=1,year=e.year,region_id=known[2],society_id=known[3],
                species_id=known[4],biome=known[5],headcount=60,subsistence="general"},"origin."..e.year)
            seen[e.year]=true
            projection[index]=shallow(e)
            projection[index].society_origin=nil
        end
    end
    for year in pairs(expected_origins) do assert(seen[year],"missing founding evidence in "..year) end
    return projection
end

local function simulate(mode)
    local w=E.WorldGen.generate(87867631)
    local run=E.Situations.configure(w,mode)
    local rng=E.RNG.for_biosphere(w)
    for year=1,223 do
        E.Biosphere.step(w,rng)
        if run and year>=222 then
            local match
            for _,r in ipairs(run.predictions) do
                if r.from.region==60 and r.to.region==59 then match=r end
            end
            assert(match and match.expected==match.actual and not match.to.hunger)
            assert(match.to.low==(year==222))
            assert(math.abs(match.actual-(year==222 and .25633825406815 or 0))<1e-8)
            print(year,match.from.food,match.to.food,match.expected,match.actual,match.reason)
        end
    end
    local saved
    local previous_sys=sys
    sys={save=function(_,s) saved=s return true end,load=function() return {} end}
    assert(E.Save.save(w))
    local actual_checksum=saved.meta.integrity_checksum
    local figures=assert(w.civilization.figures,"fixture should contain named figures")
    assert(saved.civilization.figures and saved.civilization.figures.sequence==figures.sequence,
        "save lost the figures registry")

    local legacy_world=shallow(w)
    legacy_world.chronicle=shallow(w.chronicle)
    legacy_world.civilization=shallow(w.civilization)
    legacy_world.civilization.events=before_society_origins(saved.civilization.events,false)
    legacy_world.chronicle.entries=before_society_origins(saved.chronicle.entries,true)
    assert(E.Save.save(legacy_world))
    local before_origins=saved.meta.integrity_checksum
    legacy_world.chronicle.entries=before_disaster_impact(legacy_world.chronicle.entries,w.planet.climate.disaster_log)
    assert(E.Save.save(legacy_world))
    local before_disasters=saved.meta.integrity_checksum
    legacy_world.civilization,legacy_world.chronicle.entries=before_expansion_receipts(legacy_world.civilization,legacy_world.chronicle.entries)
    assert(E.Save.save(legacy_world))
    local before_expansions=saved.meta.integrity_checksum
    legacy_world.civilization=before_trade_postings(legacy_world.civilization)
    assert(E.Save.save(legacy_world))
    local before_trades=saved.meta.integrity_checksum
    legacy_world.chronicle.entries=before_autonomous_receipts(saved.chronicle.entries)
    assert(E.Save.save(legacy_world))
    local before_receipts=saved.meta.integrity_checksum

    -- Preserve the precise pre-institution save while keeping named figures.
    -- The #263 projection then also predates the figures registry.
    local old_civ=legacy_world.civilization
    old_civ.science=shallow(w.civilization.science)
    old_civ.events=before_institution_evidence(saved.civilization.events)
    old_civ.science.events=before_institution_evidence(saved.civilization.science.events)
    assert(E.Save.save(legacy_world))
    local before_institutions=saved.meta.integrity_checksum
    old_civ.figures=nil
    assert(E.Save.save(legacy_world))
    sys=previous_sys
    print(mode,actual_checksum,before_origins,before_disasters,before_expansions,before_trades,before_receipts,before_institutions,saved.meta.integrity_checksum,rng:get_state())
    assert(rng:get_state()==384296546)
    if jit and jit.arch=="x64" then
        assert(actual_checksum=="784143a8","complete modern save changed")
        assert(before_origins=="32084a87","the change is not limited to validated founding facts")
        assert(before_disasters=="2d147daa","the change is not limited to eleven validated disaster archive proofs")
        assert(before_expansions=="0787988b","the change is not limited to four validated expansion postings and proofs")
        assert(before_trades=="7b079422","the change is not limited to directed trade postings")
        assert(before_receipts=="04a4f3ca","the change is not limited to autonomous receipts")
        assert(before_institutions=="376b204b","the change is not limited to institution evidence")
        assert(saved.meta.integrity_checksum=="584f6108","immutable legacy save changed")
    end
    return {world=w,rng=rng,checksum=actual_checksum}
end

equal(simulate("off"),simulate("shadow"),"run")
print("Shadow parity: complete state, RNG, founding, disaster and institution receipts match off; pre-receipt and legacy checksums unchanged")
