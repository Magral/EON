-- Two unrelated standard societies. Portraits only reconstruct their
-- dated equipment; nobody is declared a smith or personal inventor here.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.figures_reader"
local G=require "scripts.figure_epoch_gallery"
local P=require "hybrid.figure_portrait"
local Q=require "scripts.figure_epoch_style"
local C=require "scripts.civic_technology_rules"
local Fauna=require "hybrid.story_fauna"
local function yes() return true end
local function run(seed,last,observe)
    local w=assert(W.new_standard(seed,true,true))
    local r=assert(T.start(w))
    while w.meta.year<last do
        if r.phase=="seeking" then w,r=T.advance_detached(w,yes);assert(w,r)
        else
            if r.phase=="choice" and r.choice_kind=="creator" then
                assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
            elseif r.phase=="choice" and r.choice_kind=="community" then
                local q=assert(T.community_quote(w));w=assert(T.resolve_community(w,q.id,"delegate",yes))
            else assert(r.phase=="chapter" or r.phase=="quiet") end
            r=assert(T.start(w))
        end
        if observe then observe(w) end
    end
    return w
end
local function copy(t)
    local v={};for k,x in pairs(t) do v[k]=x end;return v
end
for _,d in ipairs{
    {1047290,1,9,"Шелай",121,129,134,21,17,138,26,103,127,152,1579069565},
    {3874973,3,13,"Саиор",195,201,205,158,19,211,178,249,322,234,44367162},
} do
    local seed,li,i,name,birth,adult,first,kin,child,nextyear,nextkin,range,metal,year,key=unpack(d)
    local prior,sketch
    local w=run(seed,year,function(state)
        if state.meta.year==first and not prior then
            local v=assert(F.select(state,li,i))
            prior=true;sketch=assert(P.describe(v.line,v.person))
            assert(v.person.name==name and v.person.adult_year==adult and v.person.portrait.k==key)
            assert(#G.rows({world=state,world_index=1},v)==0)
            local q=assert(Q.resolve(state,v.line,v.person,{year=first,live=true}))
            assert(q.source==range and q.kit==2)
        end
    end)
    assert(prior and w.meta.year==year)
    local v=assert(F.select(w,li,i))
    local l,p=v.line,v.person
    local stamp=E.Save.boundary_stamp(w)
    local req={world=w,world_index=1}
    local rows=G.rows(req,v)
    assert(p.name==name and p.birth_year==birth and p.adult_year==adult and p.status=="resident")
    assert(p.portrait.k==key and not p.death_year and l.species_id=="grazer")
    local face=assert(P.describe(l,p))
    assert(face.file=="grazer_upright" and face.file==sketch.file
        and face.variation==sketch.variation and face.flip==sketch.flip and face.mark_x==sketch.mark_x and face.mark_y==sketch.mark_y)
    assert(#rows==2 and rows[1].kin_id==kin and not rows[1].event_id and rows[1].year==first
        and rows[1].outfit.source==range and rows[2].event_id==metal and rows[2].year==year)
    local child_record,retry
    for _,e in ipairs(w.civilization.figures.events) do
        if e.id==kin then child_record=e elseif e.id==nextkin then retry=e end
    end
    assert(child_record and retry and child_record.kind=="birth" and child_record.parent_id==p.id
        and child_record.figure_id==l.people[child].id and l.people[child].birth_year==first and first>adult
        and child_record.region_id==l.founding.region_id and child_record.year==first and retry.parent_id==p.id)
    assert(P.civic_image(l,p,rows[1].outfit)=="citizen_grazer_upright_ranges")
    assert(P.civic_image(l,p,rows[2].outfit)=="citizen_grazer_upright_metal")
    assert(P.comparison_pair(l,p,rows[1].outfit,rows[2].outfit) and E.Save.boundary_stamp(w)==stamp)
    local events=w.civilization.figures.events
    events[#events+1]=child_record
    local fallback=G.rows({world=w,world_index=1},v)
    assert(#fallback==2 and fallback[1].kin_id==nextkin and fallback[1].year==nextyear)
    events[#events]=nil
    local a,b=child_record.region_id,retry.region_id
    child_record.region_id,retry.region_id=0,0
    assert(#G.rows({world=w,world_index=1},v)==0)
    child_record.region_id,retry.region_id=a,b
    local wrong=copy(rows[2].outfit); wrong.style=C.list[4].name
    assert(not P.civic_image(l,p,wrong))
    wrong=copy(rows[2].outfit); wrong.material="worked_stock"
    assert(not P.civic_image(l,p,wrong))
    wrong=copy(rows[2].outfit); wrong.material_source=range
    assert(not P.civic_image(l,p,wrong))
    p.adult_year=year+1
    local known_range=assert(Q.resolve(w,l,p,rows[1].when))
    assert(known_range.source==range and known_range.material_source==range and known_range.kit==2
        and not P.civic_image(l,p,known_range))
    assert(not Q.resolve(w,l,p,rows[2].when) and not P.civic_image(l,p,rows[2].outfit)
        and #G.rows({world=w,world_index=1},v)==0)
    p.adult_year=adult
    local metal_when,metal_look=rows[2].when,assert(Q.resolve(w,l,p,rows[2].when))
    assert(metal_look.source==metal and metal_look.material_source==metal
        and P.civic_image(l,p,metal_look)=="citizen_grazer_upright_metal")
    local entries,record=w.chronicle.entries
    for _,e in ipairs(entries) do if e.id==metal then record=e;break end end
    entries[#entries+1]=copy(assert(record))
    assert(not Q.resolve(w,l,p,metal_when) and #G.rows({world=w,world_index=1},v)==0)
    entries[#entries]=nil
    local old=l.portrait_base.body; l.portrait_base.body=nil
    assert(P.describe(l,p).file=="grazer_a" and not P.civic_image(l,p,rows[2].outfit))
    l.portrait_base.body=old
    local species
    for _,s in ipairs(w.planet.biosphere.species) do if s.id==l.species_id then species=s end end
    assert(Fauna.shape(species,seed)=="grazer_a" and E.Save.boundary_stamp(w)==stamp)
    print("GRAZER TALL METAL PASS",seed,p.id,p.name,p.portrait.k,first,kin,range,year,metal,"natural atlas unchanged")
end
