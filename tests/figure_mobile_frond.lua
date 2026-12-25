-- Ordinary confirmed founders keep one body across two actual local technologies.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local P=require "hybrid.figure_portrait"
local Q=require "scripts.figure_epoch_style"
local G=require "scripts.figure_epoch_gallery"
local R=require "scripts.figures_reader"
local F=require "hybrid.story_fauna"
local T=require "scripts.figure_family_tree"

local seed,id=87867631,"plant_mobile_frond"
local function step(w,year)
    while w.meta.year<year do
        local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
end
local function shape(w)
    for _,s in ipairs(w.planet.biosphere.species) do
        if s.id=="spore_fern" then return F.shape(s,w.meta.seed) end
    end
end
local w=assert(W.new_standard(seed,true,true))
step(w,116)
local f=assert(R.select(w,1,1))
local l,p=f.line,f.person
assert(l.founding.year==116 and l.founding.region_id==95 and f.person.name=="Реиам")
assert(p.portrait.k==1931601191 and l.portrait_base.f=="plant" and shape(w)=="plant")
assert(not Q.resolve(w,l,p,Q.date(w,l,p)))
assert(l.portrait_base.body==id and P.reconstructed_body(l,p)==id and p.adult_year==116)
local first=assert(P.describe(l,p))
assert(first.file==id and first.ratio>.75 and first.ratio<1.20)
step(w,128)
local early=assert(Q.resolve(w,l,p,Q.date(w,l,p,82)))
assert(early.year==128 and early.source==82 and P.civic_image(l,p,early)=="citizen_mobile_frond_tools")
step(w,147)
local late=assert(Q.resolve(w,l,p,Q.date(w,l,p,100)))
assert(late.year==147 and late.source==100 and P.civic_image(l,p,late)=="citizen_mobile_frond_cultivation")
assert(P.comparison_pair(l,p,early,late))
local wrong={};for k,value in pairs(late) do wrong[k]=value end
wrong.material_source=82;assert(not P.civic_image(l,p,wrong))
wrong.material_source=100;wrong.style="Несуществующая технология";assert(not P.civic_image(l,p,wrong))
local now=assert(P.describe(l,p))
assert(p.status=="resident" and not p.death_year and first.body==now.body and first.flip==now.flip
    and first.mark_x==now.mark_x and first.mark_y==now.mark_y and first.ratio==now.ratio)
local graph=T.index(l,147)
local child=assert(l.people[2])
assert(graph.parents[2]==1 and child.parent_id==p.id and P.reconstructed_body(l,child)==id
    and child.species_id==l.species_id and child.portrait.k~=p.portrait.k)
local stamp=E.Save.boundary_stamp(w)
local view=assert(R.select(w,1,1))
local source=G.rows({world=w,world_index=1},view)
assert(shape(w)=="plant" and #source==2 and source[1].event_id==82 and source[2].event_id==100)
-- The exact sampled identity and flat frond source remain mandatory.
local base=l.portrait_base
base.kind="rosette"; assert(not P.reconstructed_body(l,p));base.kind=nil
base.f="alpine_fern"; assert(not P.reconstructed_body(l,p));base.f="plant"
local species=child.species_id
child.species_id="burrower"; assert(not P.reconstructed_body(l,child) and not T.index(l,147).parents[2]);child.species_id=species
assert(E.Save.boundary_stamp(w)==stamp)
-- Old saved records without a body key keep the old appearance and both
-- old galleries. The integrated path never writes a replacement on a read.
base.body=nil
local old_stamp=E.Save.boundary_stamp(w)
assert(not P.reconstructed_body(l,p) and P.describe(l,p).file=="plant")
assert(P.civic_image(l,p,early)=="citizen_plant" and P.civic_image(l,p,late)=="citizen_plant_cultivation")
local rows=G.rows({world=w,world_index=1},view)
assert(#rows==2 and rows[1].event_id==82 and rows[2].event_id==100
    and P.comparison_pair(l,p,rows[1].outfit,rows[2].outfit))
assert(E.Save.boundary_stamp(w)==old_stamp)
base.body=id
assert(E.Save.boundary_stamp(w)==stamp)
print("EON MOBILE FROND AND GEAR",seed,l.name,p.name,p.id,p.portrait.k,early.year,late.year,stamp,"old gallery distinct")
-- Founding of a different observed variant keeps its exact taxon and tree.
local variant=assert(W.new_standard(seed,true,true))
step(variant,175)
local w2=assert(R.select(variant,2,1))
assert(w2.line.founding.year==175 and w2.line.species_id=="spore_fern_s10")
assert(w2.person.species_id==w2.line.species_id and w2.line.portrait_base.f=="plant")
assert(P.describe(w2.line,w2.person).file==id and not P.describe(l,w2.person))
print("EON MOBILE FROND DISTINCT VARIANT",variant.meta.seed,w2.line.name,w2.line.species_id,w2.person.id)

-- The ordinary reader and tree may select the same young individual. Already
-- completed society technology must not fit their adult artwork prematurely.
local Turn=require "scripts.civilization_turn"
local function ordinary_at(seed,year)
    local world=assert(W.new_standard(seed,true,true))
    while world.meta.year<year do
        if world.creator.pending then
            assert(E.Creator.choose(world,world.creator.pending.id,"observe")); E.Chronicle.collect(world)
        end
        assert(Turn.start(world)); world=assert(Turn.advance_detached(world,function() return true end))
    end
    assert(world.meta.year==year)
    return world
end
local world=ordinary_at(87867631,128)
local young=assert(R.select(world,1,2))
local adult=assert(R.select(world,1,1))
local function look(ctx,v)
    return Q.resolve(ctx,v.line,v.person,Q.date(ctx,v.line,v.person))
end
local before=E.Save.boundary_stamp(world)
assert(young.person.name=="Нарун" and young.person.birth_year==122 and young.person.adult_year==131
    and young.person.id=="lineage.civilization_1.2" and young.person.portrait.k==1075512430
    and T.index(young.line,128).parents[2]==1 and P.describe(young.line,young.person).body==id)
local pre=assert(look(world,young))
assert(pre.source==82 and pre.year==128 and not P.civic_image(young.line,young.person,pre))
assert(P.civic_image(adult.line,adult.person,look(world,adult))=="citizen_mobile_frond_tools")
assert(not P.civic_image(adult.line,adult.person,nil))
local date_unknown={}
for k,value in pairs(assert(look(world,adult))) do date_unknown[k]=value end
date_unknown.year=nil
assert(not P.civic_image(adult.line,adult.person,date_unknown))
local years=adult.person.adult_year; adult.person.adult_year=nil
assert(not P.civic_image(adult.line,adult.person,look(world,adult)))
adult.person.adult_year=years
assert(E.Save.boundary_stamp(world)==before)
local older=ordinary_at(87867631,131)
local same_person=assert(R.select(older,1,2))
assert(same_person.person.portrait.k==young.person.portrait.k and same_person.person.id==young.person.id
    and P.civic_image(same_person.line,same_person.person,look(older,same_person))=="citizen_mobile_frond_tools")
-- Opening an 128 record after reaching 131 must never show the later adult kit.
local older_historical=Q.resolve(older,same_person.line,same_person.person,Q.date(older,same_person.line,same_person.person,82))
assert(older_historical and older_historical.year==128 and not P.civic_image(same_person.line,same_person.person,older_historical))
-- A genuine dated descendant may show the young cutout in life or in a
-- historical chapter. This is not a state change/second stored portrait.
local q=young.person
local stamp2=E.Save.boundary_stamp(older)
assert(P.frond_youth(young.line,q,128) and P.frond_youth(same_person.line,same_person.person,128))
assert(not P.frond_youth(same_person.line,same_person.person,131))
assert(not P.frond_youth(young.line,q,nil) and not P.frond_youth(young.line,q,121)
    and not P.frond_youth(young.line,q,128.4) and not P.frond_youth(young.line,q,"128")
    and not P.frond_youth(young.line,adult.person,128))
local function mutate(owner,key,val)
    local prior=owner[key];owner[key]=val
    assert(not P.frond_youth(young.line,q,128),key)
    owner[key]=prior
end
mutate(q,"adult_year",nil)
mutate(q,"birth_year",nil)
mutate(q,"first_seen",123)
mutate(q,"relation","unknown")
mutate(q,"parent_id","lineage.civilization_1.99")
mutate(q,"parent_id",q.id)
mutate(q,"species_id","grazer")
mutate(q,"death_year",127)
mutate(q.portrait,"k",q.portrait.k+1)
mutate(young.line,"untraced",128)
mutate(young.line.portrait_base,"body",nil)
mutate(adult.person,"species_id","filter_feeder")
mutate(adult.person,"adult_year",123)
assert(P.describe(young.line,q).body==id and P.describe(young.line,q).file==id)
assert(E.Save.boundary_stamp(older)==stamp2 and E.Save.boundary_stamp(world)==before)
local a,b=P.fit_frame({file="plant_mobile_frond_young",body=id,young=true,ratio=640/676},{w=700,h=780},1,1)
assert(a<=640.001 and b<=676.001 and b>670)
print("EON FROND AGE DATING",world.meta.seed,world.meta.year,older.meta.year,young.person.name,pre.source,before,young.person.portrait.k)

-- Early grazers had the same bypass; the later range kit already checked age.
local plains=ordinary_at(1047290,99)
local ila,ta=assert(R.select(plains,1,3)),assert(R.select(plains,1,2))
local open=assert(look(plains,ila))
assert(ila.person.name=="Илет" and ila.person.birth_year==95 and ila.person.adult_year==103
    and ila.person.portrait.k==273151190 and P.describe(ila.line,ila.person).body=="grazer_upright"
    and open.source==86 and open.year==99 and not P.civic_image(ila.line,ila.person,open))
assert(ta.person.name=="Таиун" and ta.person.adult_year==99
    and P.civic_image(ta.line,ta.person,look(plains,ta))=="citizen_grazer_upright_tools")
print("EON GRAZER AGE DATING",plains.meta.seed,99,ila.person.name,ila.person.adult_year,open.source,ta.person.name)

-- Keep the confirmed late-family cases in this existing CI gate.
dofile("tests/figure_mobile_frond_metal.lua")
