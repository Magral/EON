-- Real standard Turns, with explicitly delegated Community decisions.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.figures_reader"
local P=require "hybrid.figure_portrait"
local Fauna=require "hybrid.story_fauna"
local function yes() return true end
local function run(seed,goal)
    local w=assert(Slots.new_standard(seed,true,true))
    local r=assert(T.start(w))
    while w.meta.year<goal do
        if r.phase=="seeking" then w,r=T.advance_detached(w,yes);assert(w,r)
        else
            if r.phase=="choice" and r.choice_kind=="creator" then
                assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
            elseif r.phase=="choice" and r.choice_kind=="community" then
                local q=assert(T.community_quote(w));w=assert(T.resolve_community(w,q.id,"delegate",yes))
            else assert(r.phase=="chapter" or r.phase=="quiet") end
            r=assert(T.start(w))
        end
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
local seed=102606106
local w=run(seed,106)
assert(w.meta.year==106)
local bio=w.planet.biosphere
assert(find(bio.speciation_log,9).year==22 and find(bio.speciation_log,11).year==35)
local ids={"spore_fern","spore_fern_s9","spore_fern_s9_s11"}
for index,id in ipairs(ids) do
    local species=assert(find(bio.species,id))
    assert(species.parent_species_id==ids[index-1])
    local file,_,_,_,plan=Fauna.shape(species,seed)
    assert(file=="plant" and not plan)
end
local root=assert(F.select(w,1,1))
assert(root.person.name=="Реиет" and root.person.portrait.k==148506630 and P.reconstructed_body(root.line,root.person)=="plant_mobile_frond")
local v=assert(F.select(w,2,1))
local l,p=v.line,v.person
assert(v.line.species_id==ids[3] and p.name=="Реиам" and p.adult_year==106 and p.first_seen==106 and p.portrait.k==1818169475)
local marker=E.Save.boundary_stamp(w)
local line,person,body=F.founding_portrait(w,91)
assert(line==l and person==p and body=="fern_branch_walker" and P.describe(l,p).file==body)
assert(l.portrait_base.parent_split==9 and l.portrait_base.split==11 and l.founding.region_id==69)
assert(w.planet.map.regions[l.founding.region_id].biome=="temperate_forest")
assert(E.Save.boundary_stamp(w)==marker)
for _,what in ipairs{{l.portrait_base,"parent_split",8},{l.portrait_base,"split",10},
    {l.portrait_base,"kind","rosette"},{p.portrait,"k",1818169476},{l.founding,"person_id",root.person.id},
    {p,"species_id",ids[2]}} do
    local t,k,bad=unpack(what);local old=t[k];t[k]=bad
    assert(not P.reconstructed_body(l,p),k)
    t[k]=old
end
local archive=copy(w)
local old=F.select(archive,2,1)
old.line.portrait_base.body,old.line.portrait_base.split,old.line.portrait_base.parent_split=nil,nil,nil
local stamp=E.Save.boundary_stamp(archive)
assert(not F.founding_portrait(archive,91) and P.describe(old.line,old.person).file=="plant")
assert(E.Save.boundary_stamp(archive)==stamp)
local function rejected(edit)
    local bad=copy(archive)
    local line=F.select(bad,2,1).line
    edit(bad.planet.biosphere,line)
    P.record_founding_body(line,bad)
    assert(not line.portrait_base.body and not line.portrait_base.split and not line.portrait_base.parent_split)
end
for _,edge in ipairs{9,11} do
    rejected(function(b)
        for i,row in ipairs(b.speciation_log) do if row.id==edge then table.remove(b.speciation_log,i);break end end
    end)
    rejected(function(b)
        local copied=copy(find(b.speciation_log,edge));b.speciation_log[#b.speciation_log+1]=copied
    end)
    rejected(function(b) find(b.speciation_log,edge).child_lineage_id="spore_fern/S0" end)
    rejected(function(b) find(b.speciation_log,edge).parent_lineage_id="burrower" end)
end
rejected(function(b) find(b.species,ids[2]).parent_species_id="burrower" end)
rejected(function(b) find(b.species,ids[3]).origin_year=39 end)
rejected(function(b,l) l.portrait_base.kind="rosette" end)
print("EON FERN BRANCH PASS",seed,9,22,11,35,91,106,69,p.id,p.portrait.k,"root and both natural ancestors")
local late=run(seed,175)
local function row(late,index)
    local G=require "scripts.figure_epoch_gallery"
    return G.rows({world=late,world_index=1},F.select(late,2,index))
end
local v=assert(F.select(late,2,3))
assert(v.person.name=="Тарет" and v.person.birth_year==114 and v.person.adult_year==120 and v.person.death_year==148)
local d=assert(find(late.civilization.figures.events,12))
assert(d.kind=="birth" and d.parent_id==v.person.id and d.year==125 and d.lineage_id==v.line.id
    and v.line.people[6].id==d.figure_id and v.line.people[6].name=="Ульель")
local old_stamp=E.Save.boundary_stamp(late)
local rows=row(late,3)
assert(#rows==2 and rows[1].year==125 and rows[1].kin_id==12 and not rows[1].event_id
    and rows[1].outfit.source==104 and rows[2].year==138 and rows[2].event_id==117)
assert(P.civic_image(v.line,v.person,rows[1].outfit)=="citizen_fern_branch_tools")
assert(P.civic_image(v.line,v.person,rows[2].outfit)=="citizen_fern_branch_field")
local bad=copy(rows[1].outfit);bad.year=118
assert(not P.civic_image(v.line,v.person,bad))
local v2=F.select(late,2,8)
local other=row(late,8)
assert(v2.person.name=="Саиис" and v2.person.adult_year==136 and v2.line==v.line)
assert(#other==2 and other[1].year==138 and other[1].event_id==117
    and other[2].year==166 and other[2].event_id==154 and not other[1].kin_id)
assert(P.civic_image(v2.line,v2.person,other[2].outfit)=="citizen_fern_branch_metal")
assert(P.comparison_pair(v2.line,v2.person,other[1].outfit,other[2].outfit))
assert(E.Save.boundary_stamp(late)==old_stamp)
local without=copy(late)
for j=#without.civilization.figures.events,1,-1 do
    local e=without.civilization.figures.events[j]
    if e.kind=="birth" and e.parent_id==v.person.id then table.remove(without.civilization.figures.events,j) end
end
assert(#row(without,3)==0)
local prior=copy(late)
local was=F.select(prior,2,8)
was.person.adult_year=nil
assert(#row(prior,8)==0)
print("EON FERN BRANCH ERA PASS",v.person.id,125,12,138,117,v2.person.id,138,117,166,154)
local v3=F.select(late,2,11)
local third=row(late,11)
local child=assert(find(late.civilization.figures.events,48))
assert(v3.person.name=="Таиис" and v3.person.adult_year==142
    and child.kind=="birth" and child.parent_id==v3.person.id and child.lineage_id==v3.line.id and child.year==150)
assert(#third==2 and third[1].year==150 and third[1].kin_id==48 and third[1].outfit.source==117
    and third[2].year==166 and third[2].event_id==154)
local immature=copy(third[1].outfit);immature.year=138
assert(not P.civic_image(v3.line,v3.person,immature))
local inconsistent=copy(late)
local check=F.select(inconsistent,2,11)
check.person.portrait.k=check.person.portrait.k+1
assert(not P.civic_image(check.line,check.person,third[1].outfit) and #row(inconsistent,11)==0)
print("EON FERN BRANCH THIRD PERSON",v3.person.id,150,48,166,154)
