-- Two unrelated adults from ordinary worlds; the two ID namespaces are not interchangeable.
local E = require "scripts.eon"
local Turn = require "scripts.civilization_turn"
local Slots = require "scripts.world_slots"
local Reader = require "scripts.figures_reader"
local Portrait = require "hybrid.figure_portrait"
local Gallery = require "scripts.figure_epoch_gallery"

local function copy(t)
    if type(t)~="table" then return t end
    local out={}
    for k,v in pairs(t) do out[k]=copy(v) end
    return out
end
if not sys or not sys.get_save_file then
    local files={}
    sys={get_save_file=function(_,n) return n end,
        load=function(k) return copy(files[k] or {}) end,
        save=function(k,v) files[k]=copy(v);return true end}
end
local function yes() return true end
local function play(seed,year)
    local w=assert(Slots.new_standard(seed,true,true))
    local r=assert(Turn.start(w))
    while w.meta.year<year do
        if r.phase=='seeking' then
            w,r=Turn.advance_detached(w,yes);assert(w,r)
        else
            if r.phase=='choice' and r.choice_kind=='creator' then
                assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
            elseif r.phase=='choice' and r.choice_kind=='community' then
                local q=assert(Turn.community_quote(w))
                w=assert(Turn.resolve_community(w,q.id,'delegate',yes))
            else assert(r.phase=='quiet' or r.phase=='chapter') end
            r=assert(Turn.start(w))
        end
    end
    return w
end

for _,c in ipairs{
    {69651375,244,3,5,222,1550483218,188,216,227,232,"filter_feeder_s12","Реиан"},
    {35230650,322,2,10,309,1370675121,257,285,313,309,"filter_feeder_s13","Вейир"}
} do
    local seed,year,li,pi,adult,key,wet,wy,ky,metal,species,name=unpack(c)
    local function verify(w)
        local v=assert(Reader.select(w,li,pi));local p,l=v.person,v.line
        assert(l.species_id==species and p.name==name and p.portrait.k==key and p.adult_year==adult)
        assert(Portrait.reconstructed_body(l,p)=='filter_branch_upright')
        local book,hs=w.chronicle.entries,{}
        for _,e in ipairs(book) do
            if e.id==wet or e.id==metal then hs[e.id]=e;assert(e.society_id==l.society_id) end
        end
        assert(hs[wet].year==wy and hs[metal].year==year)
        local kin
        -- The family register is shared by all houses. An unrelated birth can shift
        -- this numeric ID without changing the historical person or their child.
        -- Bind evidence by the actual biological key, not another household's offset.
        for _,e in ipairs(w.civilization.figures.events) do
            if e.year==ky and e.kind=="birth" and e.parent_id==p.id and e.lineage_id==l.id
                and e.settlement_id==l.settlement_id and e.society_id==l.society_id then
                assert(not kin);kin=e
            end
        end
        assert(kin and kin.id and kin.id>0)
        local child=assert(l.people[tonumber(kin.figure_id:match("%.(%d+)$"))])
        assert(child.id==kin.figure_id and child.parent_id==p.id and child.species_id==species and child.birth_year==ky)
        local kid=kin.id
        local st={world=w,world_index=1}
        local rows=Gallery.rows(st,v);assert(#rows==2)
        local early,late=rows[1],rows[2]
        assert(early.kin_id==kid and early.year==ky and early.outfit.source==wet and early.event_id==nil)
        assert(late.event_id==metal and late.year==year and late.outfit.source==metal)
        assert(late.outfit.filtration_source==wet and late.kin_id==nil)
        assert(Portrait.civic_image(l,p,early.outfit)=="citizen_filter_branch_bed")
        assert(Portrait.civic_image(l,p,late.outfit)=="citizen_filter_branch_metal")
        assert(Portrait.comparison_pair(l,p,early.outfit,late.outfit))
        assert(Gallery.action(st,v,"figure_epoch_gallery_open") and Gallery.active(st,v)==rows)
        assert(Gallery.action(st,v,"figure_epoch_gallery_back"))
        local function no_pair()
            for _,r in ipairs(Gallery.rows({world=w,world_index=1},v)) do assert(r.event_id~=metal) end
        end
        book[#book+1]=hs[wet];no_pair();book[#book]=nil
        local society=hs[wet].society_id;hs[wet].society_id="civilization_unrelated";no_pair();hs[wet].society_id=society
        -- A second real child can anchor the same father; remove all eligible
        -- kin records to test that no synthetic anchor replaces them.
        local touched={}
        for _,e in ipairs(w.civilization.figures.events) do
            if e.parent_id==p.id then touched[#touched+1]=e;e.parent_id="not_a_relative" end
        end
        no_pair();for _,e in ipairs(touched) do e.parent_id=p.id end
        p.adult_year=year+1;assert(not Portrait.civic_image(l,p,late.outfit));no_pair();p.adult_year=adult
        -- Same calendar year cannot order adulthood against a discovery.
        p.adult_year=year;assert(not Portrait.civic_image(l,p,late.outfit));no_pair()
        -- Both existing earlier kits retain their original equality boundary.
        p.adult_year=early.year
        assert(Portrait.civic_image(l,p,early.outfit)=="citizen_filter_branch_bed")
        local tools=copy(early.outfit);tools.kit=1;tools.material="local_stock"
        tools.style=require("scripts.civic_technology_rules").list[1].name
        assert(Portrait.civic_image(l,p,tools)=="citizen_filter_branch_tools")
        p.adult_year=adult
        local bad=copy(late.outfit);bad.filtration_source=nil;assert(not Portrait.civic_image(l,p,bad))
        bad=copy(late.outfit);bad.material_source=wet;assert(not Portrait.civic_image(l,p,bad))
    end
    local w=play(seed,year);local before=E.Save.boundary_stamp(w)
    verify(w);assert(before==E.Save.boundary_stamp(w))
    local slot="filter_branch_cassette_"..seed
    assert(E.Save.save(w,slot));local restored=assert(E.Save.load(slot))
    assert(before==E.Save.boundary_stamp(restored));verify(restored)
    print("SPLIT FILTER CASSETTE PASS",seed,name,key,ky,metal,year)
end
