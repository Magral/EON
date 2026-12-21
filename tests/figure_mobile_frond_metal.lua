-- Real ordinary turns; the artist reconstructs shared technology, not work.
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
    {102606106,7,"Каен",132,140,145,37,14,132,110,159,145,1454425005},
    {265119228,6,"Тарэ",114,124,131,14,11,120,155,147,191,1160587446},
} do
    local seed,j,name,birth,adult,first,kin,child,field_year,field,year,metal,key=unpack(d)
    local before,juvenile
    local w=run(seed,year,function(w)
        local y=w.meta.year
        if y>=field_year and y<adult and not juvenile then
            local v=assert(F.select(w,1,j));local l,p=v.line,v.person
            local old=assert(Q.resolve(w,l,p,Q.date(w,l,p)))
            assert(p.portrait.k==key and p.adult_year>y and old.kit==2 and old.source==field)
            assert(not P.civic_image(l,p,old) and #G.rows({world=w,world_index=1},v)==0)
            juvenile=true
        end
        if y==first and not before then
            local v=assert(F.select(w,1,j));local l,p=v.line,v.person
            before=assert(P.describe(l,p))
            local q=assert(Q.resolve(w,l,p,Q.date(w,l,p)))
            assert(p.adult_year==adult and q.kit==2 and q.source==field and P.civic_image(l,p,q)=="citizen_mobile_frond_cultivation")
            assert(not Q.date(w,l,p,metal) and #G.rows({world=w,world_index=1},v)==0)
        end
    end)
    assert(before and juvenile and w.meta.year==year)
    local v=assert(F.select(w,1,j));local l,p=v.line,v.person
    local stamp=E.Save.boundary_stamp(w)
    local function gallery() return G.rows({world=w,world_index=1},v) end
    local rows=gallery()
    assert(p.name==name and p.birth_year==birth and p.adult_year==adult and p.status=="resident")
    assert(p.portrait.k==key and not p.death_year and l.species_id=="spore_fern")
    local face=assert(P.describe(l,p))
    assert(face.file=="plant_mobile_frond" and face.file==before.file and face.variation==before.variation
        and face.flip==before.flip and face.mark_x==before.mark_x and face.mark_y==before.mark_y)
    assert(#rows==2 and rows[1].kin_id==kin and not rows[1].event_id and rows[1].year==first
        and rows[1].outfit.source==field and rows[2].event_id==metal and rows[2].year==year)
    local events,kin_record,changed=w.civilization.figures.events,nil,{}
    for _,e in ipairs(events) do
        if e.id==kin then kin_record=e end
        if e.kind=="birth" and e.parent_id==p.id then changed[#changed+1]={e,e.region_id} end
    end
    assert(kin_record and kin_record.kind=="birth" and kin_record.parent_id==p.id
        and kin_record.figure_id==l.people[child].id and l.people[child].birth_year==first and first>adult
        and kin_record.region_id==l.founding.region_id and kin_record.year==first)
    local first_image,metal_image="citizen_mobile_frond_cultivation","citizen_mobile_frond_metal"
    assert(P.civic_image(l,p,rows[1].outfit)==first_image and P.civic_image(l,p,rows[2].outfit)==metal_image)
    local known=assert(Q.resolve(w,l,p,rows[2].when))
    assert(known.source==metal and known.material_source==metal and known.style==C.list[3].name
        and P.civic_image(l,p,known)==metal_image and P.comparison_pair(l,p,rows[1].outfit,rows[2].outfit))
    for _,change in ipairs(changed) do change[1].region_id=0 end
    assert(#gallery()==0)
    for _,change in ipairs(changed) do change[1].region_id=change[2] end
    local entries,target=w.chronicle.entries
    for _,e in ipairs(entries) do if e.id==metal then target=e;break end end
    entries[#entries+1]=copy(assert(target))
    assert(not Q.resolve(w,l,p,rows[2].when) and #gallery()==0)
    entries[#entries]=nil
    local invalid=copy(known);invalid.style=C.list[4].name
    assert(not P.civic_image(l,p,invalid))
    invalid=copy(known);invalid.material="worked_stock"
    assert(not P.civic_image(l,p,invalid))
    invalid=copy(known);invalid.material_source=field
    assert(not P.civic_image(l,p,invalid))
    for _,unproven_age in ipairs{year,year+1,false} do
        p.adult_year=unproven_age or nil
        assert(not Q.resolve(w,l,p,rows[2].when) and not P.civic_image(l,p,known) and #gallery()==0)
    end
    p.adult_year=adult
    local flora
    for _,s in ipairs(w.planet.biosphere.species) do if s.id==l.species_id then flora=s end end
    assert(Fauna.shape(flora,seed)=="plant" and E.Save.boundary_stamp(w)==stamp)
    print("MOBILE FROND METAL PASS",seed,l.name,p.name,key,first,kin,field,year,metal,"natural atlas unchanged")
end
