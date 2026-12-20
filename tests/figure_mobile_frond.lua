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
