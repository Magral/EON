-- Two unrelated adults bridge these civic inventions in normal worlds.
-- This is society equipment, not a person's job or a newly invented event.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local G=require "scripts.figure_epoch_gallery"
local P=require "hybrid.figure_portrait"
local S=require "scripts.figure_epoch_style"
local D=require "scripts.figure_personal_duties"
local R=require "scripts.figures_reader"
local function step(w,year)
    while w.meta.year<year do
        local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
end
for _,t in ipairs{{1466206,1,28,140,142,173,174,133,180,222},{6,2,25,206,208,238,240,177,207,253}} do
    local seed,li,pi,adult,metal,city,death,wet,mid,cid=unpack(t)
    local w=assert(W.new_standard(seed,true,true));step(w,city-1)
    local function read() local v=assert(R.select(w,li,pi));return v,{world=w,world_index=1} end
    local v,s=read();local p,l=v.person,v.line;local k=p.portrait.k
    assert(l.portrait_base.f=="filter_b" and P.reconstructed_body(l,p)=="filter_b_swimming" and p.adult_year==adult)
    assert(#G.rows(s,v)==0)
    for _,year in ipairs{city,death} do
        step(w,year);v,s=read();local stamp=E.Save.boundary_stamp(w)
        local rows=G.rows(s,v);assert(#rows==2)
        assert(rows[1].event_id==mid and rows[1].year==metal and rows[2].event_id==cid and rows[2].year==city)
        assert(not rows[1].kin_id and not rows[2].kin_id and p.portrait.k==k)
        assert(P.civic_image(l,p,rows[1].outfit)=="citizen_filter_swimming_metal")
        assert(P.civic_image(l,p,rows[2].outfit)=="citizen_filter_swimming_sluice" and rows[2].outfit.filtration_source==wet)
        assert(G.action(s,v,"figure_epoch_gallery_open") and G.active(s,v)==rows and G.action(s,v,"figure_epoch_gallery_back"))
        assert(#D.rows(s,v)==0 and E.Save.boundary_stamp(w)==stamp)
    end
    assert(p.death_year==death and p.status=="dead")
    local function no_city() local who,state=read();for _,r in ipairs(G.rows(state,who)) do assert(r.event_id~=cid) end end
    p.adult_year=metal+1;no_city();p.adult_year=adult
    local ev
    for _,e in ipairs(w.chronicle.entries) do if e.id==cid then ev=e end end
    assert(ev);w.chronicle.entries[#w.chronicle.entries+1]=ev;no_city();w.chronicle.entries[#w.chronicle.entries]=nil
    local society=ev.society_id;ev.society_id="civilization_unrelated";no_city();ev.society_id=society
    local old=l.portrait_base.body;l.portrait_base.body=nil;no_city();l.portrait_base.body=old
    print("SWIMMER CITY PASS",seed,p.id,p.name,k,metal,city,death)
end
