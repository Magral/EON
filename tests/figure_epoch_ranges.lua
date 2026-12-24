-- Two unrelated land societies actually reach the same native pastoral milestone.
-- Clothing is a dated reconstruction, never a personal expedition or profession.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local G=require "scripts.figure_epoch_gallery"
local P=require "hybrid.figure_portrait"
local S=require "scripts.figure_epoch_style"
local C=require "scripts.civic_technology_rules"
local Tree=require "scripts.figure_family_tree"
local Reader=require "scripts.figures_reader"
local Fauna=require "hybrid.story_fauna"
local Names=require "scripts.species_names"
local function copy(t)local v={};for k,x in pairs(t) do v[k]=x end;return v end
local function run(seed,lineidx,found,site,chapter,early,later,early_id,later_id,key)
    local w=assert(W.new_standard(seed,true,true))
    local function step(target)
        while w.meta.year<target do
            local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
            if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        end
    end
    local function atlas()
        return Fauna.shape(Names.find(w,"grazer"),seed)
    end
    assert(atlas()=="grazer_a" and #w.civilization.societies==0)
    step(found)
    local f=assert(Reader.select(w,lineidx,1))
    local first
    for _,e in ipairs(w.chronicle.entries) do
        if e.id==chapter then first=e end
    end
    assert(first and first.kind=="founding" and first.society_id==f.line.society_id
        and first.year==found and first.region_id==site and f.line.founding.year==found
        and f.line.founding.region_id==site and f.person.first_seen==found)
    assert(f.line.species_id=="grazer" and f.line.portrait_base.body=="grazer_upright"
        and P.describe(f.line,f.person).file=="grazer_upright" and atlas()=="grazer_a")
    assert(not P.civic_image(f.line,f.person,S.resolve(w,f.line,f.person,S.date(w,f.line,f.person,chapter))))
    step(early)
    local v=assert(Reader.select(w,lineidx,2));local l,p=v.line,v.person
    assert(l.portrait_base.f=="grazer_a" and l.portrait_base.s==p.species_id and p.status=="resident")
    assert(P.reconstructed_body(l,p)=="grazer_upright")
    assert(p.portrait.k==key and p.adult_year<=early and Tree.index(l,early).parents[2]==1)
    local face=assert(P.describe(l,p))
    local old=assert(S.resolve(w,l,p,S.date(w,l,p,early_id)))
    assert(old.source==early_id and old.kit==1 and P.civic_frame(l,p,old))
    assert(#G.rows({world=w,world_index=1},v)==0)
    step(later)
    local stamp=E.Save.boundary_stamp(w)
    local rows=G.rows({world=w,world_index=1},v)
    assert(#rows==2 and rows[1].event_id==early_id and rows[1].year==early and rows[2].event_id==later_id and rows[2].year==later)
    local a,b=rows[1].outfit,rows[2].outfit
    assert(a.style==C.list[1].name and b.style==C.subsistence.pastoral.technology and b.kit==2)
    assert(P.civic_frame(l,p,a) and P.civic_frame(l,p,b))
    assert(P.civic_image(l,p,a)=="citizen_grazer_upright_tools"
        and P.civic_image(l,p,b)=="citizen_grazer_upright_ranges" and P.comparison_pair(l,p,a,b))
    for _,style in ipairs({C.subsistence.aquatic.technology,C.list[2].name,C.list[3].name}) do
        local wrong=copy(b);wrong.style=style;assert(not P.civic_frame(l,p,wrong))
    end
    local wrong=copy(b);wrong.material_source=early_id;assert(not P.civic_frame(l,p,wrong))
    wrong=copy(b);wrong.material="local_stock";assert(not P.civic_frame(l,p,wrong))
    local minor=copy(p);minor.adult_year=later+1;assert(not P.civic_frame(l,minor,b))
    local other=copy(p);other.species_id="filter_feeder";assert(not P.civic_frame(l,other,b))
    local historic=assert(S.resolve(w,l,p,S.date(w,l,p,early_id)))
    assert(historic.source==old.source and historic.year==old.year and historic.style==old.style)
    local after=assert(P.describe(l,p))
    assert(p.portrait.k==key and after.file==face.file and after.flip==face.flip and after.variation==face.variation)
    assert(p.status=="resident" and Tree.index(l,later).parents[2]==1 and E.Save.boundary_stamp(w)==stamp)
    local base=l.portrait_base
    base.body=nil -- Legacy saved recipes are never rewritten to a new key.
    local legacy=E.Save.boundary_stamp(w)
    assert(not P.reconstructed_body(l,p) and P.describe(l,p).file=="grazer_a")
    assert(P.civic_image(l,p,a)=="citizen_grazer_a" and P.civic_image(l,p,b)=="citizen_grazer_ranges")
    local oldrows=G.rows({world=w,world_index=1},v)
    assert(oldrows[1].event_id==early_id and oldrows[2].event_id==later_id and E.Save.boundary_stamp(w)==legacy)
    base.body="grazer_upright"
    for _,foreign in ipairs({"grazer_s1","burrower"}) do
        local tag=base.s;base.s=foreign;assert(not P.reconstructed_body(l,p));base.s=tag
    end
    local source=base.f;base.f="grazer_b";assert(not P.reconstructed_body(l,p));base.f=source
    assert(E.Save.boundary_stamp(w)==stamp and atlas()=="grazer_a")
    print("GRAZER RANGE GALLERY PASS",seed,p.id,p.name,p.portrait.k,a.year,b.year,b.source,stamp)
end
run(1047290,1,87,93,77,99,120,86,103,1129239951)
run(3874973,3,159,93,207,171,192,218,249,526219694)

-- Broad-backed grazer_b: an adult's same signed pose at two ordinary
-- settlement capabilities, not shared costume or actual recorded work.
local function hump(seed,found,site,early,later,early_id,later_id,key,death,late_metal)
    local w=assert(W.new_standard(seed,true,true))
    local function step(target)
        while w.meta.year<target do
            local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
            if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        end
    end
    assert(Fauna.shape(Names.find(w,"grazer"),seed)=="grazer_b" and #w.civilization.societies==0)
    step(found)
    local f=assert(Reader.select(w,1,1))
    assert(f.line.founding.year==found and f.line.founding.region_id==site
        and P.describe(f.line,f.person).file=="grazer_hump")
    assert(not S.resolve(w,f.line,f.person,S.date(w,f.line,f.person)))
    step(early)
    local v=assert(Reader.select(w,1,2))
    local l,p=v.line,v.person
    local face=assert(P.describe(l,p))
    assert(l.portrait_base.f=="grazer_b" and face.body=="grazer_hump" and p.portrait.k==key
        and p.first_seen<early and p.adult_year<=early and Tree.index(l,early).parents[2]==1)
    local old=assert(S.resolve(w,l,p,S.date(w,l,p,early_id)))
    assert(old.source==early_id and old.kit==1 and P.civic_image(l,p,old)=="citizen_grazer_hump_tools")
    assert(#S.history(w,l,p)==0 and #G.rows({world=w,world_index=1},v)==0)
    step(later)
    local stamp=E.Save.boundary_stamp(w)
    local rows=G.rows({world=w,world_index=1},v)
    assert(#rows==2 and rows[1].event_id==early_id and rows[1].year==early and rows[2].event_id==later_id and rows[2].year==later)
    local a,b=rows[1].outfit,rows[2].outfit
    assert(a.style==C.list[1].name and b.style==C.subsistence.pastoral.technology and b.kit==2)
    assert(P.civic_image(l,p,b)=="citizen_grazer_hump_ranges" and P.comparison_pair(l,p,a,b))
    assert(p.status=="resident" and not p.death_year and Tree.index(l,later).parents[2]==1)
    for _,style in ipairs({C.subsistence.aquatic.technology,C.list[2].name,C.list[3].name}) do
        local wrong=copy(b);wrong.style=style;assert(not P.civic_image(l,p,wrong))
    end
    local wrong=copy(b);wrong.material_source=a.source;assert(not P.civic_image(l,p,wrong))
    wrong=copy(b);wrong.material=a.material;assert(not P.civic_image(l,p,wrong))
    wrong=copy(b);wrong.year=later+1
    assert(not S.resolve(w,l,p,{year=wrong.year,live=true}))
    local had=p.adult_year;p.adult_year=later+1
    assert(not P.civic_image(l,p,b) and not S.resolve(w,l,p,{year=later,live=true}) and #S.history(w,l,p)==0)
    p.adult_year=had
    local kin=Tree.index(l,later).parents[2]
    local proof
    for _,e in ipairs(w.chronicle.entries) do if e.id==later_id then proof=e;break end end
    assert(proof and proof.source=="civilization" and proof.kind=="technology"
        and proof.society_id==l.society_id and proof.region_id==0)
    local duplicate=copy(proof);w.chronicle.entries[#w.chronicle.entries+1]=duplicate
    assert(#S.history(w,l,p)==0 and not S.resolve(w,l,p,{year=later,live=true}))
    w.chronicle.entries[#w.chronicle.entries]=nil
    local body=l.portrait_base.body;l.portrait_base.body="grazer_upright"
    assert(not P.reconstructed_body(l,p) and P.civic_image(l,p,b)~="citizen_grazer_hump_ranges")
    l.portrait_base.body=body
    local past=assert(S.resolve(w,l,p,S.date(w,l,p,early_id)))
    local after=assert(P.describe(l,p))
    assert(past.source==old.source and past.year==old.year and past.style==old.style
        and face.file==after.file and face.flip==after.flip and face.variation==after.variation
        and Tree.index(l,later).parents[2]==kin and E.Save.boundary_stamp(w)==stamp)
    step(late_metal)
    local archive=assert(Reader.select(w,1,2))
    assert(archive.person.portrait.k==key and archive.person.death_year==death and archive.person.status=="dead")
    local past_rows=G.rows({world=w,world_index=1},archive)
    assert(#past_rows==2 and past_rows[1].event_id==early_id and past_rows[2].event_id==later_id
        and Fauna.shape(Names.find(w,"grazer"),seed)=="grazer_b")
    print("GRAZER HUMP GALLERY PASS",seed,p.id,p.name,p.portrait.k,a.year,b.year,b.source,stamp)
end
hump(128,116,34,128,149,125,144,232092343,157,176)
hump(14,117,35,129,150,84,97,2122927564,156,196)

-- Tarís is documented in the range era. Later collective discoveries do
-- not extend this named resident's life or create an archival portrait.
local w=assert(W.new_standard(7,true,true))
local function until_year(y)
    while w.meta.year<y do
        local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
        if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
    end
end
until_year(163)
local v=assert(Reader.select(w,1,4))
local l,p=v.line,v.person
local shape=assert(P.describe(l,p))
assert(l.name=="Талай" and p.name=="Тарис" and p.portrait.k==2052697603 and p.adult_year==139
    and p.first_seen==129 and not p.death_year and shape.file=="grazer_hump")
local range=assert(S.resolve(w,l,p,S.date(w,l,p,135)))
assert(range.year==163 and range.source==135 and P.civic_image(l,p,range)=="citizen_grazer_hump_ranges")
-- The admitted-birth schedule changes who shares the integer loss budget.
-- Match a real registered death, not sample-capacity exit or an assumed lifespan.
until_year(179)
local die
for _,e in ipairs(w.civilization.figures.events) do
    if e.kind=="death" and e.figure_id==p.id then assert(not die);die=e end
end
assert(die and die.year==179 and die.lineage_id==l.id and die.society_id==l.society_id and die.settlement_id==l.settlement_id)
until_year(262)
v=assert(Reader.select(w,1,4));l,p=v.line,v.person
assert(w.civilization.figure_mortality_carry_version==1 and p.portrait.k==2052697603
    and w.civilization.figure_birth_sampling_version==1 and w.civilization.figure_capacity_sampling_version==1
    and p.end_reason=="death" and not p.sample_end_year and p.death_year==die.year and p.status=="dead" and p.adult_year==139 and p.birth_year==129)
local actual_record
for _,e in ipairs(w.chronicle.entries)do if e.id==221 then actual_record=e end end
assert(actual_record and actual_record.year==262 and actual_record.source=="civilization"
    and actual_record.kind=="technology" and actual_record.detail==C.list[3].name
    and actual_record.society_id==l.society_id and actual_record.region_id==0)
assert(not S.date(w,l,p,221) and not S.resolve(w,l,p,{year=262,id=221}))
assert(#G.rows({world=w,world_index=1},v)==0)
local old=assert(S.resolve(w,l,p,S.date(w,l,p,135)))
assert(old.year==163 and old.source==range.source and P.civic_image(l,p,old)=="citizen_grazer_hump_ranges")
until_year(303)
assert(p.death_year==die.year and #G.rows({world=w,world_index=1},assert(Reader.select(w,1,4)))==0)
print("GRAZER RANGE AFTER DEATH REJECTED",w.meta.seed,l.name,p.name,p.birth_year,p.death_year,actual_record.year)

-- A real member of a different register, not a surrogate witness in Talay.
-- At the birth of their child (#18, not Chronicle #18), the range era was
-- in force. The later public metal discovery did fall within this life.
w=assert(W.new_standard(128,true,true));until_year(159)
v=assert(Reader.select(w,1,8));l,p=v.line,v.person
assert(l.name=="Сарир" and p.id=="lineage.civilization_1.8" and p.name=="Ульэ" and p.portrait.k==1538010718
    and p.birth_year==144 and p.adult_year==152 and not p.death_year)
local child=l.people[15];local birth
for _,e in ipairs(w.civilization.figures.events)do if e.id==18 then assert(not birth);birth=e end end
assert(child and child.parent_id==p.id and child.birth_year==159 and child.species_id==p.species_id
    and birth and birth.kind=="birth" and birth.year==159 and birth.parent_id==p.id and birth.figure_id==child.id
    and birth.lineage_id==l.id and birth.society_id==l.society_id and birth.settlement_id==l.settlement_id)
range=assert(S.resolve(w,l,p,{year=birth.year,live=true}))
assert(range.source==144 and range.year==159 and P.civic_image(l,p,range)=="citizen_grazer_hump_ranges")
-- The actor was still a child at the actual origin of the range technology.
assert(not S.resolve(w,l,p,S.date(w,l,p,144)))
shape=assert(P.describe(l,p))
until_year(176)
local metal=assert(S.resolve(w,l,p,S.date(w,l,p,179)))
assert(metal.source==179 and metal.year==176 and metal.material_source==179 and metal.material=="metal_available"
    and P.civic_image(l,p,metal)=="citizen_grazer_hump_metal" and P.comparison_pair(l,p,range,metal))
local actual=assert(S.resolve(w,l,p,S.date(w,l,p)))
assert(actual.year==176 and actual.source==179 and P.civic_image(l,p,actual)=="citizen_grazer_hump_metal")
local current=assert(P.describe(l,p))
assert(current.file==shape.file and current.flip==shape.flip and current.variation==shape.variation
    and p.portrait.k==1538010718 and not p.death_year)
local stamp=E.Save.boundary_stamp(w)
local function rejected(owner,key,value)
    local orig=owner[key];owner[key]=value
    assert(not P.civic_frame(l,p,metal),key)
    owner[key]=orig
end
rejected(p,"adult_year",177)
rejected(p,"adult_year",nil)
rejected(p,"adult_year",151.5)
rejected(p,"death_year",175)
for _,mut in ipairs{{"style",C.list[4].name},{"material","worked_stock"},{"material_source",144},{"form",1},{"kit",4}} do
    rejected(metal,mut[1],mut[2])
end
rejected(l.portrait_base,"body",nil)
rejected(l.portrait_base,"f","grazer_a")
local record
for _,e in ipairs(w.chronicle.entries)do if e.id==179 then assert(not record);record=e end end
assert(record and record.society_id==l.society_id and record.region_id==0 and record.kind=="technology")
local notes=w.chronicle.entries
notes[#notes+1]=copy(record)
assert(#G.rows({world=w,world_index=1},v)==0 and not S.resolve(w,l,p,S.date(w,l,p)))
notes[#notes]=nil
assert(Fauna.shape(Names.find(w,"grazer"),128)=="grazer_b" and E.Save.boundary_stamp(w)==stamp)
until_year(210)
assert(p.status=="dead" and p.death_year==178)
local remembered=assert(S.resolve(w,l,p,S.date(w,l,p,179)))
assert(remembered.year==176 and P.civic_image(l,p,remembered)=="citizen_grazer_hump_metal" and not S.date(w,l,p,215))
print("GRAZER RANGE TO METAL SOURCES",w.meta.seed,l.name,p.name,p.id,p.portrait.k,birth.id,birth.year,record.id,record.year,p.death_year)
