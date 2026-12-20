-- Ordinary worlds register the body when the society is founded, not when
-- a technology unlocks. Art reconstructed for the community isn't a deed.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local P=require "hybrid.figure_portrait"
local Q=require "scripts.figure_epoch_style"
local G=require "scripts.figure_epoch_gallery"
local R=require "scripts.figures_reader"
local F=require "hybrid.story_fauna"
local T=require "scripts.figure_family_tree"
local C=require "scripts.civic_illustration"

local function step(w,year)
    while w.meta.year<year do
        local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
end
local function shape(w)
    for _,s in ipairs(w.planet.biosphere.species) do
        if s.id=="filter_feeder" then return F.shape(s,w.meta.seed) end
    end
end
local choose="filter_b_swimming"
local w=assert(W.new_standard(1466206,true,true))
assert(shape(w)=="filter_b" and #w.civilization.societies==0)
step(w,81)
local f=assert(R.select(w,1,1))
local l=f.line
assert(l.founding.year==81 and f.person.name=="Каор" and l.portrait_base.f=="filter_b" and shape(w)=="filter_b")
assert(not Q.resolve(w,l,f.person,Q.date(w,l,f.person)))
assert(P.reconstructed_body(l,f.person)==choose and l.portrait_base.body==choose)
assert(not P.civic_image(l,f.person,nil))
local face=assert(P.describe(l,f.person))
assert(face.file==choose and face.ratio>2 and shape(w)=="filter_b")
step(w,114)
local v=assert(R.select(w,1,9));local p=v.person
assert(p.id=="lineage.civilization_1.9" and p.portrait.k==1271062809)
local early=assert(Q.resolve(w,l,p,Q.date(w,l,p,133)))
local a=assert(P.describe(l,p))
assert(a.body==choose and P.civic_image(l,p,early)=="citizen_filter_swimming_bed" and p.adult_year==118)
assert(early.year==114 and early.source==133)
step(w,142)
v=assert(R.select(w,1,9));p=v.person
local stamp=E.Save.boundary_stamp(w)
local later=assert(Q.resolve(w,l,p,Q.date(w,l,p,180)))
local b=assert(P.describe(l,p))
assert(later.year==142 and later.source==180 and P.civic_image(l,p,later)=="citizen_filter_swimming_metal")
assert(P.comparison_pair(l,p,early,later))
local wrong={};for k,value in pairs(later) do wrong[k]=value end
wrong.material_source=133;assert(not P.civic_image(l,p,wrong))
wrong.material_source=180;wrong.style="Несуществующая технология";assert(not P.civic_image(l,p,wrong))
assert(a.body==b.body and a.flip==b.flip and a.mark_x==b.mark_x and a.mark_y==b.mark_y and a.ratio==b.ratio)
assert(p.parent_id and T.index(l,142).parents[9] and p.portrait.k==1271062809 and shape(w)=="filter_b")
local rows=G.rows({world=w,world_index=1},v)
assert(#rows==2 and rows[1].event_id==133 and rows[2].event_id==180)
assert(E.Save.boundary_stamp(w)==stamp)
local lineage=l.portrait_base
local source=lineage.f;lineage.f="filter_a"
assert(not P.reconstructed_body(l,p))
lineage.f=source;lineage.kind="filter_swimmer"
assert(not P.reconstructed_body(l,p))
lineage.kind=nil
if sys and sys.get_application_path then
    assert(E.Save.save(w,"filter_b_swimming_proof"))
    local loaded=assert(E.Save.load("filter_b_swimming_proof"))
    local v2=assert(R.select(loaded,1,9))
    assert(P.reconstructed_body(v2.line,v2.person)==choose and E.Save.boundary_stamp(loaded)==stamp)
end
assert(E.Save.boundary_stamp(w)==stamp)
-- An older record has no new body key. Neither its base recipe nor its
-- existing paired artwork is replaced by advancing or reopening its UI.
lineage.body=nil
local old_stamp=E.Save.boundary_stamp(w)
assert(not P.reconstructed_body(l,p) and P.describe(l,p).file=="filter_b")
assert(P.civic_image(l,p,early)=="citizen_filter_b_bed" and P.civic_image(l,p,later)=="citizen_filter_b_frame")
local still=G.rows({world=w,world_index=1},v)
assert(#still==2 and P.comparison_pair(l,p,still[1].outfit,still[2].outfit))
assert(still[1].event_id==133 and still[2].event_id==180 and E.Save.boundary_stamp(w)==old_stamp)
lineage.body=choose
assert(E.Save.boundary_stamp(w)==stamp)
print("AQUATIC BODY AND GEAR",w.meta.seed,l.name,f.person.name,p.name,p.id,p.portrait.k,early.year,later.year,stamp,"old gallery distinct")

-- A naturally observed variant has its own exact species ID but the same
-- recorded flat morphology. It does not get merged into the root family.
local variant=assert(W.new_standard(15050,true,true))
step(variant,241)
local heir=assert(R.select(variant,2,1))
assert(heir.line.founding.year==241 and heir.line.species_id=="filter_feeder_s11")
assert(heir.person.species_id==heir.line.species_id and heir.line.portrait_base.f=="filter_b")
assert(P.describe(heir.line,heir.person).file==choose)
assert(not P.describe(l,heir.person))
print("AQUATIC DISTINCT VARIANT",variant.meta.seed,heir.line.name,heir.line.species_id,heir.person.id)

-- Two genuinely founded ocean settlements use the same presentation body
-- as their exact family. Wild art and foreign/stale records do not qualify.
local function settled(world,r,id,sid,year)
    local region=world.planet.map.regions[r]
    local town,society=E.Civilization.region(world,r)
    local species=require("scripts.species_names").find(world,id)
    local before=assert(E.Save.boundary_stamp(world))
    local ratio,origin=C.filter_settlement_ratio(world,region,town,society,species)
    assert(region.biome=="ocean" and ratio==1024/396 and origin==year and society.id==sid)
    assert(F.shape(species,world.meta.seed)=="filter_b")
    local found
    for _,q in ipairs(world.civilization.figures.lines) do if q.society_id==sid then found=q end end
    local function reject(owner,key,value)
        local old=owner[key];owner[key]=value
        assert(not C.filter_settlement_ratio(world,region,town,society,species))
        owner[key]=old
    end
    reject(town,"population",0)
    reject(society,"extinct",true)
    reject(species,"extinct",true)
    reject(region,"biome","wetland")
    reject(region,"climate_mean_temperature",.1)
    reject(found,"untraced",year)
    reject(found.founding,"year",year+1)
    reject(found.founding,"settlement_id","wrong")
    reject(found.portrait_base,"body",nil)
    assert(not C.filter_settlement_ratio(world,region,town,society,
        require("scripts.species_names").find(world,id=="filter_feeder" and "burrower" or "filter_feeder")))
    assert(E.Save.boundary_stamp(world)==before)
end
settled(w,75,"filter_feeder","civilization_1",81)
settled(variant,113,"filter_feeder_s11","civilization_2",241)
print("AQUATIC RESIDENT CARD",w.meta.seed,variant.meta.seed,"confirmed ocean; wrong site, variant, date and retired proof rejected")
