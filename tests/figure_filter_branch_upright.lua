-- Two actual standard turns: the new likeness is keyed by the recorded
-- split and founding family, not a seed, narrator choice, or tool age.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.figures_reader"
local Epoch=require "scripts.figure_epoch_style"
local G=require "scripts.figure_epoch_gallery"
local P=require "hybrid.figure_portrait"
local Fauna=require "hybrid.story_fauna"
local function yes() return true end
local function run(seed,last,observe)
    local w=assert(Slots.new_standard(seed,true,true))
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
local function find(rows,id)
    for _,r in ipairs(rows) do if r.id==id then return r end end
end
local function copy(t)
    if type(t)~="table" then return t end
    local x={};for k,v in pairs(t) do x[k]=copy(v) end;return x
end
local first
local w=run(69651375,217,function(step)
    if not first and step.meta.year==185 then first=copy(step) end
end)
assert(first)
local v=assert(F.select(first,3,1))
local l,p=v.line,v.person
local sp=assert(find(first.planet.biosphere.species,l.species_id))
local loss=assert(find(first.planet.biosphere.speciation_log,12))
assert(sp.id=="filter_feeder_s12" and sp.parent_species_id=="filter_feeder" and sp.origin_year==28)
assert(loss.year==28 and loss.child_species_id==sp.id and l.founding.region_id==80)
assert(p.name=="Севис" and p.first_seen==185 and p.adult_year==185 and p.portrait.k==679870968)
local baseline=E.Save.boundary_stamp(first)
local a,b,look=F.founding_portrait(first,159)
assert(a==l and b==p and look=="filter_branch_upright" and l.portrait_base.split==12)
assert(P.describe(l,p).file==look and not Epoch.resolve(first,l,p,Epoch.date(first,l,p,159)))
local source,_,_,_,plan=Fauna.shape(sp,first.meta.seed)
assert(source=="filter_a" and not plan)
assert(E.Save.boundary_stamp(first)==baseline)
local test=P.reconstructed_body
local function invalid(obj,key,bad)
    local original=obj[key];obj[key]=bad
    assert(not test(l,p),key)
    obj[key]=original
end
invalid(l.portrait_base,"split",13)
invalid(l.portrait_base,"f","filter_b")
invalid(l.portrait_base,"kind","filter_swimmer")
invalid(l.founding,"society_id","civilization_2")
invalid(p,"species_id","filter_feeder")
local legacy=copy(first)
local old=F.select(legacy,3,1)
old.line.portrait_base.body,old.line.portrait_base.split=nil,nil
assert(not F.founding_portrait(legacy,159) and P.describe(old.line,old.person).file=="filter_a")
local function rejected(cb)
    local tampered=copy(legacy)
    local family=F.select(tampered,3,1).line
    cb(tampered,find(tampered.planet.biosphere.species,"filter_feeder_s12"))
    P.record_founding_body(family,tampered)
    assert(not family.portrait_base.body and not family.portrait_base.split)
end
rejected(function(t) t.planet.biosphere.speciation_log={} end)
rejected(function(t,s) s.parent_species_id="burrower" end)
rejected(function(t,s) s.origin_year=s.origin_year+1 end)
rejected(function(t,s) s.lineage_id=s.lineage_id.."/S99" end)
rejected(function(t)
    local log=t.planet.biosphere.speciation_log;log[#log+1]=copy(find(log,12))
end)
local root=assert(F.select(first,2,1))
assert(root.person.name=="Севель" and P.reconstructed_body(root.line,root.person)=="filter_a_risen")
local later=assert(F.select(w,3,1))
assert(later.person.portrait.k==679870968 and later.person.portrait.k==p.portrait.k)
local rows=G.rows({world=w,world_index=1},later)
assert(#rows==2 and rows[1].event_id==168 and rows[1].year==196 and rows[2].event_id==188 and rows[2].year==216)
assert(P.civic_image(later.line,later.person,rows[1].outfit)=="citizen_filter_branch_tools")
assert(P.civic_image(later.line,later.person,rows[2].outfit)=="citizen_filter_branch_bed")
assert(P.comparison_pair(later.line,later.person,rows[1].outfit,rows[2].outfit))
local kit=copy(rows[2].outfit);kit.style="неподтверждено"
assert(not P.civic_image(later.line,later.person,kit))
kit=copy(rows[2].outfit);kit.material_source=kit.source+1
assert(not P.civic_image(later.line,later.person,kit))
local dated=P.civic_frame(later.line,later.person,rows[2].outfit)
local age=later.person.adult_year
later.person.adult_year=nil
assert(not P.civic_image(later.line,later.person,rows[2].outfit))
later.person.adult_year=rows[2].year+1
assert(not P.civic_image(later.line,later.person,rows[2].outfit))
later.person.adult_year=age
assert(dated and P.civic_frame(later.line,later.person,rows[2].outfit))
if arg and arg[1]=="extra" then
    local second=run(35230650,257)
    local other
    for _,family in ipairs(second.civilization.figures.lines) do
        if family.species_id=="filter_feeder_s13" then other=family end
    end
    assert(other and other.founding.region_id==78 and other.founding.year==254)
    assert(P.reconstructed_body(other,other.people[1])=="filter_branch_upright" and other.portrait_base.split==13)
end
print("EON FILTER BRANCH PASS: 69651375 #159 y185, same identity #168 y196 → #188 y216; direct split, strict adult kit, atlas and root controls")
