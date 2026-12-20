-- The same natural flat-frond founder, across two recorded local technologies.
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local S=require "scripts.figure_epoch_style"
local F=require "hybrid.figure_portrait"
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
local w=assert(W.new_standard(87867631,true,true))
while w.meta.year<128 do step(w) end
local family=w.civilization.figures.lines[1]
local p=family.people[1]
assert(p.id=="lineage.civilization_1.1" and p.portrait.k==1931601191 and p.status=="resident" and not p.death_year and p.adult_year<=128)
assert(family.founding.region_id==95 and family.portrait_base.f=="plant" and family.portrait_base.s=="spore_fern")
local face=assert(F.describe(family,p))
local old=copy(assert(archive(w,82)))
local base=copy(family.portrait_base)
local founding
for _,e in ipairs(w.chronicle.entries) do
 if e.source=="civilization" and e.kind=="founding" and e.year==family.origin_year
     and e.society_id==family.society_id and e.region_id==family.founding.region_id then founding=copy(e);break end
end
assert(founding and not S.resolve(w,family,p,S.date(w,family,p,founding.id)))
local d1=assert(S.resolve(w,family,p,S.date(w,family,p)))
assert(d1.form==4 and d1.kit==1 and d1.source==82 and d1.material=="local_stock")
local before=assert(E.Save.boundary_stamp(w));native_save(w,"plant_y128")
while w.meta.year<147 do step(w) end
local after=assert(E.Save.boundary_stamp(w))
local d2=assert(S.resolve(w,family,p,S.date(w,family,p)))
assert(d2.form==4 and d2.kit==2 and d2.source==100 and d2.material=="worked_stock")
assert(d1.year==128 and d2.year==147 and F.civic_frame(family,p,d1) and F.civic_frame(family,p,d2))
local q=copy(d2)
for _,wrong in ipairs({"Управляемые фильтрационные угодья","Сезонные маршруты выпаса",""}) do
    q.style=wrong;assert(not F.civic_frame(family,p,q))
end
q=copy(d2);q.material_source=nil;assert(not F.civic_frame(family,p,q))
q=copy(d2);q.material="local_stock";assert(not F.civic_frame(family,p,q))
local g=require "scripts.figure_epoch_gallery"
local hist=S.history(w,family,p)
for _,width in ipairs({960,1200}) do
    local drawn=0
    local noop=function() end
    g.draw({nodes={}}, {person=p,line=family},{width=width,height=540,margin=15},hist,
      {colors={},text=noop,wrap=noop,box=noop,button=noop,portrait=function(l,person,_,_,_,outfit,fit)
        assert(l==family and person==p and fit and fit.citizen and fit.w>220 and fit.h>150)
        assert(F.civic_frame(l,person,outfit))
        drawn=drawn+1;assert(outfit.source==(drawn==1 and 82 or 100))
      end})
    assert(drawn==2)
end
assert(p.status=="resident" and not p.death_year and p==family.people[1])
assert(same(face,F.describe(family,p)) and same(base,family.portrait_base))
assert(same(old,archive(w,82)) and same(founding,archive(w,founding.id)))
assert(not S.resolve(w,family,p,S.date(w,family,p,founding.id)))
assert(same(d1,S.resolve(w,family,p,S.date(w,family,p,82))))
assert(S.resolve(w,family,p,{year=147,id=99}).kit==1)
assert(S.resolve(w,family,p,S.date(w,family,p,100)).kit==2)
for _,shape in ipairs({"rosette","canopy","unknown"}) do
 local wrong=copy(family)
 wrong.portrait_base.kind=shape
 wrong.portrait_base.parts={}
 assert(not S.resolve(w,wrong,p,S.date(w,wrong,p)))
end
assert(E.Save.boundary_stamp(w)==after)
native_save(w,"plant_y147")
print("EON PLANT ERA",w.meta.seed,128,147,p.name,p.id,p.portrait.k,founding.id,d1.source,d2.source,before,after)
