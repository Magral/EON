local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.figures_reader"
local P=require "hybrid.figure_portrait"
local function yes() return true end
for _,args in ipairs{{1047290,77,87,"grazer_upright"},{1466206,93,81,"filter_b_swimming"},{1865790641,88,86,"filter_a_risen"}} do
    local seed,id,year,art=unpack(args)
    local w=assert(W.new_standard(seed,true,true))
    while not w.civilization.societies[1] and w.meta.year<180 do
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        assert(T.start(w));w=assert(T.advance_detached(w,yes))
    end
    assert(w.meta.year==year)
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    local target=assert(F.founding_target(w,id))
    local v=assert(F.select(w,target.line_index,1))
    local stamp=E.Save.boundary_stamp(w)
    local l,p,body=F.founding_portrait(w,id)
    if art then
        assert(l==v.line and p==v.person and p.name==target.founder and body==art)
        assert(P.describe(l,p).file==body and p.adult_year==year and l.founding.person_id==p.id)
        assert(not F.founding_portrait(w,id+1) and stamp==E.Save.boundary_stamp(w))
        local function reject(row,key,bad)
            local old=row[key];row[key]=bad;assert(not F.founding_portrait(w,id),tostring(key));row[key]=old
        end
        reject(p,"adult_year",year+1)
        reject(l.portrait_base,"body",nil)
        if art=="filter_a_risen" then
            local Fauna=require "hybrid.story_fauna"
            local species
            for _,sp in ipairs(w.planet.biosphere.species) do if sp.id==l.species_id then species=sp end end
            assert(species and l.species_id=="filter_feeder" and Fauna.shape(species,seed)=="filter_a")
            assert(p.name=="Вейис" and p.portrait.k==163376268)
            reject(l.portrait_base,"body","filter_b_swimming")
            reject(l.portrait_base,"f","filter_b")
            reject(l.portrait_base,"kind","filter_morph")
            local old=l.portrait_base.body
            l.portrait_base.body=nil
            assert(P.describe(l,p).file=="filter_a" and not F.founding_portrait(w,id))
            l.portrait_base.body=old
        end
        reject(p,"portrait",nil)
        reject(p.portrait,"k",p.portrait.k+1)
        reject(l.portrait_base.t,3,"corrupt")
        reject(l.founding,"event_id",l.founding.event_id+1)
        reject(p,"death_year",year)
        reject(l,"untraced",year)
        local origin=assert(w.civilization.figures.events[1])
        assert(origin.kind=="observed" and origin.figure_id==p.id)
        reject(origin,"region_id",origin.region_id+1)
        assert(not P.founding_likeness(l,p,year+1))
        assert(stamp==E.Save.boundary_stamp(w))
        print("EON FOUNDING PORTRAIT",seed,id,year,p.id,p.name,p.portrait.k,body)
    else
        assert(target.founder==v.person.name and v.person.portrait and not l and not p and not body)
        print("EON FOUNDING PORTRAIT SAFELY UNAVAILABLE",seed,id,year,target.founder)
    end
end

-- Two independently generated ordinary worlds. The same flat grazing taxon
-- has a slender source in one and a broad source in the other.
local Civic=require "scripts.civic_illustration"
local Fauna=require "hybrid.story_fauna"
for _,case in ipairs{{6,214,218,"grazer_a","grazer_upright"},{7,272,227,"grazer_b","grazer_hump"}} do
    local seed,year,chapter,source,body=unpack(case)
    local w=assert(W.new_standard(seed,true,true))
    while w.meta.year<year do
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        assert(T.start(w)); w=assert(T.advance_detached(w,yes))
    end
    local line,founder,shown=F.founding_portrait(w,chapter)
    assert(shown==body and line.founding.year==year and P.describe(line,founder).file==body)
    local bio,b=w.planet.biosphere,line.portrait_base
    local function matching(rows,id)
        for _,r in ipairs(rows) do if r.id==id then return r end end
    end
    local species=assert(matching(bio.species,b.s))
    local society=assert(matching(w.civilization.societies,line.society_id))
    local town=assert(matching(w.civilization.settlements,line.settlement_id))
    local site=w.planet.map.regions[town.region_id]
    assert(b.s=="grazer_s9" and b.split==9 and b.f==source and Fauna.shape(species,seed)==source)
    local ratio=Civic.grazer_settlement_ratio(w,site,town,society,species)
        or Civic.grazer_hump_settlement_ratio(w,site,town,society,species)
    assert(ratio and ratio>0)
    local original=bio.speciation_log
    local event=assert(matching(original,b.split))
    local function sign(log,ok)
        bio.speciation_log=log
        b.body,b.split=nil,nil
        P.record_founding_body(line,w)
        assert((ok and b.body==body and b.split==event.id) or (not ok and b.body==nil and b.split==nil))
    end
    local stamp=E.Save.boundary_stamp(w)
    sign({},false); sign({event,event},false)
    local parent=event.parent_species_id
    event.parent_species_id="burrower"; sign({event},false); event.parent_species_id=parent
    b.f=source=="grazer_a" and "grazer_b" or "grazer_a"; sign({event},false); b.f=source
    local lineage=species.lineage_id
    species.lineage_id=lineage.."/S99"; sign({event},false)
    species.lineage_id=lineage.."/3"; sign({event},true); species.lineage_id=lineage
    sign(original,true)
    assert(stamp==E.Save.boundary_stamp(w))
    print("EON SPLIT FOUNDING PORTRAIT",seed,year,chapter,line.name,founder.name,source,body,town.region_id)
end
