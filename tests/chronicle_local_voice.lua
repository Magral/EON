local E=require'scripts.eon';local W=require'scripts.world_slots';local V=require'scripts.chronicle_view';local F=require'scripts.figures_reader'
local function copy(t)if type(t)~="table"then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local files={};sys={get_save_file=function(_,n)return n end,save=function(k,w)files[k]=copy(w);return true end,load=function(k)return copy(files[k])end}
local function years(seed,n)
 local w=assert(W.new_standard(seed,true,true));assert(w.civilization.figure_mortality_carry_version==1 and w.civilization.figure_birth_sampling_version==1)
 while w.meta.year<n do local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)end end
 return w
end
local X=require "scripts.chronicle_local_voice"
local _,view,before,after=require("tests.chronicle_literary_view_probe")(E,V,F,"local_voice")
local function body(r)
 for _,z in ipairs(r)do if z.scale==.59 or z.scale==.69 or z.scale==.61 then return z.text end end
end
local function flat(r)local t={};for _,z in ipairs(r)do t[#t+1]=z.text end;return table.concat(t,"|")end
local groups={
 fern={87867631,268,{{"technology","Ранние орудия"},{"flourishing"},{"technology","Земледелие и разведение"},{"scientific_discovery","Устойчивая агротехника"},{"era_transition"},{"school"}}},
 burrow={1780393,254,{{"decline"},{"abandoned"},{"collapse"},{"revival"}}},
 grass={1047290,186,{{"technology","Металлургия"},{"technology","Сезонные маршруты выпаса"}}},
 water={1466206,196,{{"technology","Ранние орудия"},{"technology","Металлургия"},{"technology","Городское хозяйство"}}},
 border={69651375,584,{{"war"},{"peace"}}},
 policy={15050,330,{{"green_movement"},{"rebuilding"}}}
}
local expected={
 [87867631]={[82]=true,[84]=true,[100]=true,[151]=true,[204]=false,[101]=false},
 [1780393]={[249]=true,[269]=true,[270]=true,[292]=false},[1047290]={[132]=true,[103]=false},
 [1466206]={[119]=true,[180]=true,[222]=true},[15050]={[288]=true,[167]=false,[408]=false},
 [69651375]={[626]=true,[643]=true}}
local want=arg and arg[1]or"all"
local function run(w,which)
 local seenrows=0
 local stamp=assert(E.Save.boundary_stamp(w));assert(W.save(1,w));local loaded=assert(W.load(1));assert(stamp==E.Save.boundary_stamp(loaded))
 for _,q in ipairs(which)do
  local e;for _,p in ipairs(w.chronicle.entries)do if p.kind==q[1] and (not q[2]or p.detail==q[2]) and (not q[3] or p.data and p.data.id==q[3])then e=p;break end end
  assert(e,"missing ordinary case "..w.meta.seed.."/"..q[1]);seenrows=seenrows+1
  if e then local z;for _,p in ipairs(loaded.chronicle.entries)do if p.id==e.id then z=p;break end end
   local x=X.read(w,e);local xx=X.read(loaded,z);assert((x and x.text)==(xx and xx.text))
   local s;for _,width in ipairs{960,1200}do
    local old,buttons=view(w,e,width,before);local current,controls=view(w,e,width,after)
    assert(buttons==controls and #old==#current);local o,n=body(old),body(current);assert(o and n,e.kind)
    local delta=0;for i,a in ipairs(old)do local b=current[i];assert(a.x==b.x and a.y==b.y and a.w==b.w and a.scale==b.scale);if a.text~=b.text then delta=delta+1;assert(a.text==o and b.text==n)end end;assert(delta==(n==o and 0 or 1))
    local l=body((view(loaded,z,width,after)));assert(l==n and E.Save.boundary_stamp(w)==stamp)
    assert(expected[w.meta.seed][e.id]~=nil and expected[w.meta.seed][e.id]==(n~=o),"unexpected A/B "..e.id.."/"..width)
    if n~=o then assert(x and n==x.text,"unsupported replacement");assert(not n:find("сектор",1,true))else assert(flat(current)==flat(old))end
    print("SAMPLE",w.meta.seed,e.id,e.year,e.kind,e.detail,width,n==o and "keep" or x.form,o,n, x and table.concat(x.refs,"/")or"-")
    if n~=o and not s then s=true
     local resident=e.source=="lifecycle" and w.chronicle.lifecycle_events or (e.source=="politics" and w.civilization.politics.events or w.civilization.events)
     local src;for _,v in ipairs(resident)do if v.kind==e.kind and v.year==e.year and (v.civilization_id or v.a_id)==e.society_id and (v.region_id or 0)==e.region_id and v.detail==e.detail then src=v;break end end
     assert(src);local d=src.detail;src.detail="contradiction";assert(not X.read(w,e));src.detail=d
     local f;for _,v in ipairs(w.chronicle.entries)do if v.id==x.origin then f=v;break end end
     if f and e.source~="politics"then local oid=f.society_origin.species_id;f.society_origin.species_id="foreign";assert(not X.read(w,e));f.society_origin.species_id=oid else local r=e.ref;e.ref="foreign";assert(not X.read(w,e));e.ref=r end
     local y=w.meta.year;w.meta.year=e.year-1;assert(not X.read(w,e));w.meta.year=y
     local list=w.chronicle.entries;list[#list+1]=e;assert(not X.read(w,e));list[#list]=nil
    end
   end
  else print("ABSENT",w.meta.seed,q[1],q[2])end
 end
 assert(seenrows==#which and E.Save.boundary_stamp(w)==stamp)
end
for k,g in pairs(groups)do if k==want or want=="all"then run(years(g[1],g[2]),g[3])end end
if want=="exchange" or want=="all" then local w,_,_,job=require("tests.figure_founding_later").cases(15050);run(w,{{"strategic_finished",nil,job}})end
