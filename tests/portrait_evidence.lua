-- Real inputs and deliberately unverifiable historical records.
local E=require "scripts.eon"
local Art=require "scripts.chronicle_art"
local Fauna=require "hybrid.story_fauna"
local W=E.WorldGen.generate(1331161550)
local bio=W.planet.biosphere
local current
for _,s in ipairs(bio.species) do
    if s.id=="spore_fern" then current=s end
end
assert(current and Fauna.shape(current,W.meta.seed)=="plant","ordinary views lost the painted fern")
assert(not Art.origin(W,current.id,W.meta.year),"do not turn a current profile into a historic portrait")

-- A controlled split and later mutation, separated to test the two evidence
-- sources. Authentic split shapes are also verified in the shipping UI.
local parent=current
local founder={thermal_optimum=.32,moisture_optimum=.39,mobility=.24}
local id="spore_fern_s26"
local hist={id=id,lineage_id="spore_fern/S26",parent_species_id=parent.id,parent_lineage_id=parent.lineage_id,
    role=parent.role,origin_year=140,founder_traits=founder,traits={mobility=.98}}
local split={id=26,year=140,region_ids={122},child_species_id=id,child_lineage_id=hist.lineage_id,
    parent_species_id=parent.id,parent_lineage_id=parent.lineage_id,
    thermal_optimum=founder.thermal_optimum,moisture_optimum=founder.moisture_optimum}
W.meta.year=155
bio.species[#bio.species+1]=hist
bio.speciation_log={split}
local e={source="speciation",kind="speciation",species_id=id,year=140,region_id=122}
local book=assert(Art.subject(W,e))
local family,year=Art.origin(W,id,155)
assert(family and year==140 and family.traits==founder and book.traits==founder)
local file,silhouette=Fauna.shape(book,W.meta.seed)
local f,shape=Fauna.shape(family,W.meta.seed)
assert(f==file and shape==silhouette)
assert(select(2,Fauna.shape(hist,W.meta.seed))~=silhouette,"current mutation was not distinct")
hist.traits.mobility=.03
assert(select(2,Fauna.shape(Art.origin(W,id,155),W.meta.seed))==silhouette,"historical shape used present mutation")
assert(not Art.origin(W,id,139),"line has not appeared")
assert(not Art.origin(W,id,156),"future date")
assert(not Art.origin(W,"mystery",155))
bio.speciation_log={split,split}
assert(not Art.origin(W,id,155),"ambiguous archive")
bio.speciation_log={}
assert(not Art.origin(W,id,155),"missing archive")
bio.speciation_log={split}
split.region_ids={0}
assert(not Art.origin(W,id,155),"malformed location")
split.region_ids={122}
split.child_lineage_id="spore_fern/S90"
assert(not Art.origin(W,id,155),"conflicting lineage")

local saved_gui,saved_vmath=_G.gui,_G.vmath
local atlas_count=0
_G.vmath={vector3=function(...)return {...}end,vector4=function(...)return {...}end}
_G.gui={new_box_node=function()return {}end,set_material=function(n,v)n.material=v end,
    set=function(n,k,v)n[k]=v end,set_color=function(n,v)n.color=v end,
    set_texture=function()atlas_count=atlas_count+1 end}
local quiet=Fauna.unrecorded(0,0,220,{portrait=true})
assert(quiet.material=="chronicle_plate" and quiet.plate_view[4]==4)
local no_resident=Fauna.unrecorded(0,0,90,{portrait=false,anchored=true})
assert(not no_resident.material and no_resident.color[4]==0 and atlas_count==0)
_G.gui,_G.vmath=saved_gui,saved_vmath
print("EON PORTRAIT EVIDENCE PASS: current life, same confirmed historic silhouette, no current mutation drift, unknown/date/location refusal, no photo or fictional resident")
return true
