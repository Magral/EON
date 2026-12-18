-- Natural ordinary founder, before and after real recorded local technology.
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
local w=assert(W.new_standard(3874973,true,true))
while w.meta.year<138 do step(w) end
local family=w.civilization.figures.lines[2]
local p=family.people[1]
assert(p.id=="lineage.civilization_2.1" and p.portrait.k==1718056175 and p.status=="resident" and p.adult_year<=138)
assert(family.founding.region_id==101 and family.portrait_base.f=="burrow" and family.portrait_base.s=="burrower")
assert(not S.resolve(w,family,p,S.date(w,family,p)))
local face=assert(F.describe(family,p));local old=copy(assert(archive(w,147)));local base=copy(family.portrait_base)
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
assert(E.Save.boundary_stamp(w)==after)
print("EON BURROW ERA",w.meta.seed,138,139,p.name,p.id,p.portrait.k,d.source,before,after,"face, legs, historic event unaltered in data")
