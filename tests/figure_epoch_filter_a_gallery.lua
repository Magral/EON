local E=require "scripts.eon"
local W=require "scripts.world_slots"
local Reader=require "scripts.figures_reader"
local Epoch=require "scripts.figure_epoch_style"
local Gallery=require "scripts.figure_epoch_gallery"
local Portrait=require "hybrid.figure_portrait"
local function copy(t)
    if type(t)~="table" then return t end
    local out={};for k,v in pairs(t) do out[k]=copy(v) end;return out
end
local world=assert(W.new_standard(3874973,true,true))
local function advance(year)
    while world.meta.year<year do
        local r=E.RNG.for_biosphere(world);E.Biosphere.season_step(world,r);world.rng_states.biosphere=r:get_state()
        if world.creator.pending then assert(E.Creator.choose(world,world.creator.pending.id,"observe"));E.Chronicle.collect(world) end
    end
end
local function read(w)
    local v=assert(Reader.select(w,1,17))
    assert(v.person.id=="lineage.civilization_1.17" and v.person.portrait.k==873500867)
    return v,{world=w,world_index=1,figure_person=17,nodes={}}
end
advance(176)
local before,s=read(world)
assert(before.person.adult_year==150 and #Gallery.rows(s,before)==0)
advance(177)
local v,state=read(world)
local stamp=E.Save.boundary_stamp(world)
local rows=Gallery.rows(state,v)
assert(#rows==2)
local metal,city=rows[1],rows[2]
assert(metal.kin_id==58 and metal.event_id==nil and metal.year==163 and metal.when.id==nil and metal.when.kin_id==58)
assert(city.kin_id==nil and city.year==177 and city.when.id==227 and city.event_id==227)
assert(v.line.people[36].parent_id==v.person.id and v.line.people[36].birth_year==163 and metal.outfit.source==178)
assert(not Portrait.civic_frame(v.line,v.person,Epoch.resolve(world,v.line,v.person,Epoch.date(world,v.line,v.person,178))))
assert(city.outfit.source==227 and city.outfit.filtration_source==142 and metal.outfit.kit==city.outfit.kit)
assert(Portrait.comparison_key(v.line,v.person,metal.outfit,true)=="citizen_filter_risen_metal")
assert(Portrait.comparison_key(v.line,v.person,city.outfit,true)=="citizen_filter_risen_city")
assert(Portrait.comparison_pair(v.line,v.person,metal.outfit,city.outfit))
assert(not Portrait.comparison_pair(v.line,v.person,metal.outfit,metal.outfit))
assert(Gallery.action(state,v,"figure_epoch_gallery_open") and Gallery.active(state,v)==rows)
assert(Gallery.action(state,v,"figure_epoch_gallery_back") and state.figure_person==17)
assert(stamp==E.Save.boundary_stamp(world))
-- Existing saves keep their own old body and paired original equipment.
local old=copy(world)
local old_v,old_state=read(old)
old_v.line.portrait_base.body=nil
local old_rows=Gallery.rows(old_state,old_v)
assert(#old_rows==2 and old_v.person.portrait.k==v.person.portrait.k)
assert(Portrait.describe(old_v.line,old_v.person).file=="filter_a")
assert(Portrait.civic_image(old_v.line,old_v.person,old_rows[1].outfit)=="citizen_filter_a_metal")
assert(Portrait.civic_image(old_v.line,old_v.person,old_rows[2].outfit)=="citizen_filter_a_city")
local function negative(rewrite)
    local w=copy(world);local v,s=read(w)
    rewrite(w,v.line,v.person)
    local r=Gallery.rows(s,v)
    for _,q in ipairs(r) do assert(not q.kin_id and q.event_id~=227) end
end
local function trace(w,seq,id)
    for i,e in ipairs(w.civilization.figures.events) do
        if id and e.parent_id==id or not id and e.id==seq then return e,i end
    end
end
local function history(w,id)
    for i,e in ipairs(w.chronicle.entries) do if e.id==id then return e,i end end
end
negative(function(w,_,p)
    local q=w.civilization.figures.events
    for i=#q,1,-1 do if q[i].parent_id==p.id then table.remove(q,i) end end
end)
negative(function(_,_,p) p.adult_year=167 end) -- would not be adult at either registry observation
negative(function(_,_,p) p.status="dead";p.death_year=177 end)
negative(function(w,_,p)
    for _,e in ipairs(w.civilization.figures.events) do
        if e.parent_id==p.id then e.society_id="civilization_unrelated" end
    end
end)
negative(function(w)
    local q=w.civilization.figures.events;q[#q+1]=copy(trace(w,58));q[#q+1]=copy(trace(w,68))
end)
negative(function(w) local _,i=history(w,142);table.remove(w.chronicle.entries,i) end)
negative(function(w) w.chronicle.entries[#w.chronicle.entries+1]=copy(history(w,142)) end)
negative(function(w) history(w,227).detail="Становится городом" end)
negative(function(w) w.chronicle.entries[#w.chronicle.entries+1]=copy(history(w,227)) end)
negative(function(w)
    history(w,178).year=177 -- Two incomparable culture discoveries in the final year.
end)
print("EON FILTER A GALLERY",v.person.id,v.person.name,v.person.portrait.k,metal.year,metal.kin_id,city.year,city.event_id,stamp)

world=assert(W.new_standard(3426999,true,true))
advance(174)
local alternate,host=assert(Reader.select(world,1,29)),{world=world,world_index=1}
local looks=Gallery.rows(host,alternate)
assert(alternate.person.name=="Илан" and alternate.person.portrait.k==41081253)
assert(#looks==2 and looks[1].year==159 and looks[1].kin_id==66 and looks[1].outfit.source==169
    and looks[2].year==174 and looks[2].event_id==196)
print("EON FILTER A GALLERY SECOND WORLD",alternate.person.id,alternate.person.name,looks[1].year,looks[1].kin_id,looks[2].year,looks[2].event_id)
