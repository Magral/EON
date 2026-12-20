local E=require "scripts.eon"
local W=require "scripts.world_slots"
local G=require "scripts.figure_epoch_gallery"
local P=require "hybrid.figure_portrait"
local D=require "scripts.figure_personal_duties"
local w=assert(W.new_standard(1466206,true,true))
while w.meta.year<142 do
    local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
end
local v=require("scripts.figures_reader").select(w,1,9)
local l,p=v.line,v.person
local stamp=E.Save.boundary_stamp(w)
assert(l.portrait_base.f=="filter_b" and l.portrait_base.kind==nil and p.portrait.k==1271062809)
assert(p.id=="lineage.civilization_1.9" and p.name=="Таран")
local view={world=w,world_index=1}
local rows=G.rows(view,v)
assert(#rows==2 and rows[1].event_id==133 and rows[1].year==114 and rows[2].event_id==180 and rows[2].year==142)
local c=require "scripts.civic_technology_rules"
assert(rows[1].outfit.style==c.subsistence.aquatic.technology and rows[2].outfit.style==c.list[3].name)
for _,row in ipairs(rows) do assert(P.civic_frame(l,p,row.outfit)) end
for _,trial in ipairs({{2,"worked_stock",c.list[2].name},{3,"metal_available",c.list[4].name},{1,"local_stock",c.list[1].name},{2,"wrong",c.subsistence.aquatic.technology}}) do
    local e={form=1,kit=trial[1],material=trial[2],style=trial[3],source=180,material_source=180,year=142}
    assert(not P.civic_frame(l,p,e))
end
assert(#D.rows(view,v)==0 and stamp==E.Save.boundary_stamp(w))
print("EON FILTER B CULTURE PASS",p.id,p.portrait.k,rows[1].event_id,rows[1].outfit.style,rows[2].event_id,rows[2].outfit.style,"no personal attribution")
