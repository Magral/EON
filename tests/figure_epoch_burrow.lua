-- A named settler keeps a distinct upright anatomy across an actual local
-- opening of technology. A prehistoric ecology cutout is not his childhood.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local S=require "scripts.figure_epoch_style"
local F=require "hybrid.figure_portrait"
local Fauna=require "hybrid.story_fauna"
local function copy(t)
 if type(t)~="table" then return t end
 local out={};for k,v in pairs(t) do out[k]=copy(v) end;return out
end
local function same(a,b)
 if a==b then return true end
 if type(a)~=type(b) or type(a)~="table" then return false end
 for k,v in pairs(a) do if not same(v,b[k]) then return false end end
 for k in pairs(b) do if a[k]==nil then return false end end
 return true
end
local function step(w)
 local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
 if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
end
local function archive(w,id)
 for _,e in ipairs(w.chronicle.entries)do if e.id==id then return e end end
end
local function native_save(w,name)
 if sys and sys.get_application_path then assert(E.Save.save(w,name));local b=assert(E.Save.load(name));assert(E.Save.boundary_stamp(b)==E.Save.boundary_stamp(w)) end
end
local w=assert(W.new_standard(3874973,true,true))
while w.meta.year<138 do step(w) end
local family=w.civilization.figures.lines[2]
local p=family.people[1]
assert(p.id=="lineage.civilization_2.1" and p.portrait.k==1718056175 and p.status=="resident" and p.adult_year<=138)
assert(family.founding.region_id==101 and family.portrait_base.f=="burrow" and family.portrait_base.s=="burrower")
assert(not S.resolve(w,family,p,S.date(w,family,p)))
local face=assert(F.describe(family,p))
assert(face.file=="burrow_upright" and face.body=="burrow_upright" and face.ratio<1)
assert(F.reconstructed_body(family,p)==face.body and family.portrait_base.body==face.body)
local original_species
for _,sp in ipairs(w.planet.biosphere.species) do if sp.id==p.species_id then original_species=sp end end
assert(Fauna.shape(assert(original_species),w.meta.seed)=="burrow")
local old=copy(assert(archive(w,147)));local base=copy(family.portrait_base)
local before=assert(E.Save.boundary_stamp(w));native_save(w,"burrow_y138")
while w.meta.year<139 do step(w) end
local after=assert(E.Save.boundary_stamp(w));local d=assert(S.resolve(w,family,p,S.date(w,family,p)))
assert(d.form==3 and d.kit==1 and d.source==176 and d.material=="local_stock")
assert(p.status=="resident" and same(face,F.describe(family,p)) and same(base,family.portrait_base) and same(old,archive(w,147)))
assert(not S.resolve(w,family,p,S.date(w,family,p,147)) and not S.resolve(w,family,p,{year=139,id=175}))
assert(S.resolve(w,family,p,S.date(w,family,p,176)).form==3)
native_save(w,"burrow_y139")
for _,spec in ipairs({{"warm_burrow",nil,nil},{"burrow","burrow_compact",{}},{"burrow","unknown",{}}}) do
 local wrong=copy(family);wrong.portrait_base.f,wrong.portrait_base.kind,wrong.portrait_base.parts=unpack(spec)
 assert(not S.resolve(w,wrong,p,S.date(w,wrong,p)))
end
-- A child's established parent and anatomy survive read-only reconstruction.
-- Same-species membership is not guessed from a matching name or body file.
local Tree=require "scripts.figure_family_tree"
local child=family.people[2]
assert(child.parent_id==p.id and child.relation=="biological" and child.portrait.k~=p.portrait.k)
assert(Tree.index(family,139).parents[2]==1 and F.describe(family,child).file==face.file)
assert(F.civic_frame(family,p,d) and F.civic_image(family,p,d)=="citizen_burrow_upright_tools")
local dc=assert(S.resolve(w,family,child,S.date(w,family,child)))
assert(child.adult_year==137 and F.civic_frame(family,child,dc) and F.reconstructed_body(family,child)==face.body)
local invalid=copy(family)
invalid.founding=nil
assert(not F.reconstructed_body(invalid,invalid.people[1]))
invalid=copy(family);invalid.founding.person_id=invalid.people[2].id
assert(not F.reconstructed_body(invalid,invalid.people[1]))
invalid=copy(family);invalid.portrait_base.kind="burrow_compact"
assert(not F.reconstructed_body(invalid,invalid.people[1]))
invalid=copy(family);invalid.portrait_base.body=nil
assert(F.describe(invalid,invalid.people[1]).file=="burrow")
assert(not F.reconstructed_body(family,copy(p)))
local wrong=copy(d);wrong.style="Неизвестный уклад";assert(not F.civic_frame(family,p,wrong))
wrong=copy(d);wrong.kit=2;assert(not F.civic_frame(family,p,wrong))
wrong=copy(d);wrong.material_source=175;assert(not F.civic_frame(family,p,wrong))
local toddler=copy(child);toddler.adult_year=140;assert(not F.civic_frame(family,toddler,dc))
local saved=child.species_id
for _,sp in ipairs(w.planet.biosphere.species) do
 if sp.id~=saved then child.species_id=sp.id;break end
end
assert(child.species_id~=saved)
local graph=Tree.index(family,139)
assert(not graph.known(2) and not graph.parents[2] and not F.describe(family,child) and not F.civic_frame(family,child,dc))
child.species_id=saved
assert(Tree.index(family,139).parents[2]==1)
assert(E.Save.boundary_stamp(w)==after)
print("EON BURROW ERA",w.meta.seed,138,139,p.name,p.id,p.portrait.k,d.source,before,after,face.file)
local other=assert(W.new_standard(1780393,true,true))
while other.meta.year<203 do step(other) end
local l2=assert(other.civilization.figures.lines[1]);local p2=l2.people[1]
assert(l2.species_id=="burrower" and l2.founding.year==203 and p2.portrait.k==920075815)
assert(F.reconstructed_body(l2,p2)==face.body and not S.resolve(other,l2,p2,S.date(other,l2,p2)))
local before2=E.Save.boundary_stamp(other)
while other.meta.year<216 do step(other) end
local descendant=l2.people[2];local face2=assert(F.describe(l2,p2));local young=assert(F.describe(l2,descendant))
assert(Tree.index(l2,216).parents[2]==1 and descendant.portrait.k~=p2.portrait.k
    and face2.body==face.body and young.body==face.body and p2.first_seen==203)
native_save(other,"burrow_1780393_y216")
print("EON BURROW FOUNDER",other.meta.seed,l2.name,p2.name,face2.body,before2,E.Save.boundary_stamp(other))

-- The biography is an upper-body view of the same sprite. The miniature
-- favours the muzzle and eyes, and neither mode applies to an ancestor or
-- another species. Expanded frames still obey the source-pixel bounds.
local view_stamp=E.Save.boundary_stamp(other)
assert(F.nornik_detail(p2,S.date(other,l2,p2))=="grasp")
assert(F.nornik_detail(descendant,S.date(other,l2,descendant))=="face")
assert(F.nornik_detail(descendant,{year=descendant.adult_year})=="grasp")
assert(F.nornik_detail(descendant,nil)=="face")
for _,dims in ipairs{{195,226,1,1},{233,226,1,1},{56,56,2,2},{138,99,2.5,2}} do
    local w,h,sx,sy=unpack(dims)
    for _,mode in ipairs{"grasp","face"} do
        local fit={w=w,h=h,nornik_focus=mode}
        local fx,fy,zoom,aperture,limits=F.nornik_focus(face2,fit)
        assert(fx>.30 and fx<.33 and fy>.11 and fy<.29 and zoom.w>fit.w and zoom.h>fit.h)
        assert(not F.nornik_focus({file="burrow"},fit))
        assert(not F.nornik_focus({body="grazer_upright"},fit))
        local aw,ah=F.fit_frame(face2,zoom,sx,sy)
        local bw,bh=F.fit_frame(face2,fit,sx,sy)
        assert(aw>bw and ah>bh and aw*sx<=640.001 and ah*sy<=720.001)
        local r=mode=="face" and {.161,.014,.457,.219} or {.021,.014,.596,.526}
        local cw,ch=aperture/aw,h/ah
        if limits then cw,ch=math.min(cw,limits.w),math.min(ch,limits.h) end
        local left,top=fx-cw*.5,fy-ch*.5
        assert(left<=r[1] and top<=r[2] and left+cw>=r[3] and top+ch>=r[4])
    end
end
assert(E.Save.boundary_stamp(other)==view_stamp)

-- Narrel was born after the early workshop opening. Show it only at a
-- recorded adult date in her own life, never at the older society chapter.
local P=require "scripts.figures_reader"
local G=require "scripts.figure_epoch_gallery"
while w.meta.year<157 do step(w) end
local v=assert(P.select(w,2,4))
local narrel,l=v.person,v.line
local shape=F.describe(l,narrel)
assert(narrel.name=="Нарель" and narrel.portrait.k==1297273539 and narrel.first_seen==143 and narrel.adult_year==153)
assert(not S.date(w,l,narrel,176))
local early=assert(S.resolve(w,l,narrel,S.date(w,l,narrel)))
assert(early.year==157 and early.source==176 and F.civic_image(l,narrel,early)=="citizen_burrow_upright_tools")
assert(not F.civic_frame(l,narrel,S.resolve(w,l,narrel,{year=152})))
assert(#G.rows({world=w,world_index=1},v)==0)
while w.meta.year<171 do step(w) end
v=assert(P.select(w,2,4))
local stamp=E.Save.boundary_stamp(w)
local looks=G.rows({world=w,world_index=1},v)
assert(#looks==2 and looks[1].kin_id==48 and looks[1].event_id==nil and looks[1].year==157
    and looks[1].outfit.source==176 and looks[2].event_id==217 and looks[2].kin_id==nil and looks[2].year==171)
assert(v.line.people[8].parent_id==v.person.id and v.line.people[8].birth_year==157
    and same(shape,F.describe(v.line,v.person)) and F.comparison_pair(v.line,v.person,looks[1].outfit,looks[2].outfit))
assert(F.civic_image(v.line,v.person,looks[2].outfit)=="citizen_burrow_upright_agriculture")
local youth=assert(P.select(w,2,9))
assert(youth.person.adult_year==172 and not F.civic_frame(youth.line,youth.person,looks[2].outfit))
local function mutate(owner,key,val)
    local orig=owner[key];owner[key]=val
    assert(#G.rows({world=w,world_index=1},P.select(w,2,4))==0,tostring(key))
    owner[key]=orig
end
local anchors={}
for _,e in ipairs(w.civilization.figures.events) do
    if e.kind=="birth" and e.parent_id==narrel.id and e.year<171 then anchors[#anchors+1]=e end
end
assert(#anchors==2 and anchors[1].id==48 and anchors[1].region_id==l.founding.region_id
    and v.line.people[8].id==anchors[1].figure_id)
-- An invalid first bridge falls through to the next independent real birth.
local good_region=anchors[1].region_id
anchors[1].region_id=good_region+1
local alternate=G.rows({world=w,world_index=1},P.select(w,2,4))
assert(#alternate==2 and alternate[1].kin_id==anchors[2].id and alternate[1].year==163)
mutate(anchors[2],"region_id",good_region+1)
anchors[1].region_id=good_region
for _,arg in ipairs{{"society_id","civilization_other"},{"parent_id","lineage.civilization_2.1"}} do
    local prev=anchors[1][arg[1]];anchors[1][arg[1]]=arg[2]
    mutate(anchors[2],arg[1],arg[2]);anchors[1][arg[1]]=prev
end
mutate(narrel,"adult_year",167)
mutate(v.line.portrait_base,"body",nil)
local c=w.chronicle.entries
for _,id in ipairs{176,217} do
    local e=assert(archive(w,id))
    c[#c+1]=copy(e)
    assert(#G.rows({world=w,world_index=1},P.select(w,2,4))==0)
    c[#c]=nil
end
assert(E.Save.boundary_stamp(w)==stamp)
print("EON BURROW ADULT GALLERY",w.meta.seed,narrel.name,narrel.id,narrel.portrait.k,looks[1].kin_id,looks[1].year,looks[2].event_id,looks[2].year,stamp)
