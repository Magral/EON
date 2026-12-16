local E=require "scripts.eon"
local V=require "scripts.chronicle_view"
local w=E.WorldGen.generate(1331161550)
local rng=E.RNG.for_biosphere(w)
while w.meta.year<112 do
    E.Biosphere.season_step(w,rng)
    w.rng_states.biosphere=rng:get_state()
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
end
local id=94
local got=assert(V.recorded_site(w,id))
assert(got.event_id==id and got.region_id==109 and got.year==112)
got.region_id=1
assert(V.recorded_site(w,id).region_id==109)
assert(not V.recorded_site(w,-id) and not V.recorded_site(w,tostring(id)))
local e=assert(V.links(w,id))
assert(e.kind=="founding")
local kind=e.kind
for _,k in ipairs{"microshield_inherited","kalduzh_dispersal_sustained","k2_tidal_survey_measured",
    "k2_civic_reserve_used","shaorn_wild_crossing_arrived"} do
    e.kind=k;assert(not V.recorded_site(w,id),"protected entry mapped without its dedicated evidence")
end
e.kind=kind
for _,r in ipairs{0,-1,109.5,129,"109"} do
    e.region_id=r;assert(not V.recorded_site(w,id),"invalid region produced a map link")
end
e.region_id=109
local map=w.planet.map
local r=map.regions[109]
local x=r.x;r.x=0;assert(not V.recorded_site(w,id))
r.x=x;r.id=108;assert(not V.recorded_site(w,id));r.id=109
local width=map.width;map.width=nil;assert(not V.recorded_site(w,id));map.width=width
map.regions[109]=true;assert(not V.recorded_site(w,id));map.regions[109]=r
local saved_year=w.meta.year
assert(V.recorded_site(w,id).year==112 and w.meta.year==saved_year)
print("EON RECORDED CHAPTER SITE PASS: real first society r109, exact archive ID, no invalid/fallback sites or clock")
