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
local function copy(t)local v={};for k,x in pairs(t) do v[k]=x end;return v end
local function run(seed,lineidx,early,later,early_id,later_id,key)
    local w=assert(W.new_standard(seed,true,true))
    local function step(target)
        while w.meta.year<target do
            local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
            if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
        end
    end
    step(early)
    local v=assert(Reader.select(w,lineidx,2));local l,p=v.line,v.person
    assert(l.portrait_base.f=="grazer_a" and l.portrait_base.s==p.species_id and p.status=="resident")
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
    print("GRAZER RANGE GALLERY PASS",seed,p.id,p.name,p.portrait.k,a.year,b.year,b.source,stamp)
end
run(1047290,1,99,120,86,103,1129239951)
run(3874973,3,171,192,218,249,526219694)
