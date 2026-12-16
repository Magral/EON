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
    legacy_world.civilization=before_trade_postings(w.civilization)
    assert(E.Save.save(legacy_world))
    local before_trades=saved.meta.integrity_checksum
    legacy_world.chronicle=shallow(w.chronicle)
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
    print(mode,actual_checksum,before_trades,before_receipts,before_institutions,saved.meta.integrity_checksum,rng:get_state())
    assert(rng:get_state()==384296546)
    if jit and jit.arch=="x64" then
        assert(actual_checksum=="0787988b","complete modern save changed")
        assert(before_trades=="7b079422","the change is not limited to directed trade postings")
        assert(before_receipts=="04a4f3ca","the change is not limited to autonomous receipts")
        assert(before_institutions=="376b204b","the change is not limited to institution evidence")
        assert(saved.meta.integrity_checksum=="584f6108","immutable legacy save changed")
    end
    return {world=w,rng=rng,checksum=actual_checksum}
end

equal(simulate("off"),simulate("shadow"),"run")
print("Shadow parity: complete state, RNG and institution receipts match off; pre-receipt and legacy checksums unchanged")
