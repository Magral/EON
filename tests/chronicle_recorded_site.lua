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

-- Natural new branch at 64; later settlement of a new wild region. Run through
-- ordinary Turn and confirm both historical identity and modeled observations.
local Slots=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local Range=require "pixel.species_range"
local K=require "scripts.k2_history_view"
w=assert(Slots.new_standard(104729,true))
local observed,prior=0,0
local function committed() return true end
for _=1,1300 do
    if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe")); E.Chronicle.collect(w) end
    local status=T.status(w)
    if status and status.phase=="choice" and status.choice_kind=="community" then
        local q=assert(T.community_quote(w))
        w=assert(T.resolve_community(w,q.id,q.can_decline and "decline" or "delegate",committed))
    elseif not status or status.phase~="seeking" then assert(T.start(w))
    else w=assert(T.advance_detached(w,committed)) end
    local record=V.recorded_site(w,57)
    if record then
        local s=assert(w.planet.biosphere.species[record.species_index])
        assert(s.id=="cyanobacteria_s15" and record.region_id==52 and record.year==64)
        observed=s.populations[36]
        if observed>0 then
            assert(prior==0 and w.meta.year==80 and w.planet.climate.season_index==4)
            assert(s.migration_in[36]==observed and observed<1)
            local p=w.planet.map
            local r=p.regions[36]
            local yaw=((r.x-.5)/p.width-.5)*math.pi*2
            local pitch=(.5-(r.y-.5)/p.height)*math.pi
            local stamp=assert(E.Save.boundary_stamp(w))
            local rows=Range.visible(p,{x=300,y=260,radius=180,yaw=yaw,pitch=pitch,cam={zoom=1}},s)
            local reached
            for _,row in ipairs(rows) do if row.region==36 and row.amount==observed then reached=true end end
            assert(reached and stamp==E.Save.boundary_stamp(w))
            local birth=assert(V.links(w,57))
            birth.species_id="missing_branch";assert(not V.recorded_site(w,57).species_index)
            birth.species_id="cyanobacteria";assert(not V.recorded_site(w,57).species_index)
            birth.species_id=s.id;birth.year=65;assert(not V.recorded_site(w,57).species_index)
            birth.year=64
            local extinct=s.extinct;s.extinct=true
            local extinct_species=p and w.planet.biosphere.species[assert(V.recorded_site(w,57).species_index)]
            assert(extinct_species==s and Range.draw({},{},{},s)=="ВЫБРАННЫЙ ВИД ВЫМЕР")
            s.extinct=extinct
            break
        end
        prior=observed
    end
end
assert(observed>0,"normal turn never witnessed the new region")
local view={history_visit=57,history_visit_kind="CHRONICLE REGION",history_visit_species=true,
    pixel_focus_region=52,pixel_focus_kind="CHRONICLE REGION"}
K.clear_focus(view)
assert(not view.history_visit_species and not view.history_visit and not view.pixel_focus_region)
print("EON RECORDED SPECIES PASS: #57 r52 y64, first real arrival r36 y80, exact branch and no clock change")
