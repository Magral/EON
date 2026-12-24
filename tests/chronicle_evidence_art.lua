local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local V=require'scripts.chronicle_view';local F=require'scripts.figures_reader'
local N=require'scripts.chronicle_literary';local C=require'scripts.chronicle_civic_scenes'
local function copy(t)if type(t)~="table"then return t end;local o={}for k,v in pairs(t)do o[k]=copy(v)end;return o end
local store={};sys={get_save_file=function(a,b)return b end,load=function(k)return copy(store[k])end,save=function(k,v)store[k]=copy(v);return true end}
local _,view,before,after=require('tests.chronicle_literary_view_probe')(E,V,F,'art',true)
local function find(w,id)for i,q in ipairs(w.chronicle.entries)do if q.id==id then return q,i end end end
local function remove(t,f)for i=#t,1,-1 do if f(t[i])then table.remove(t,i)end end end
local totals={worlds=0,pages=0,placements=0};local represented={}
local cases={{3874973,168,182,false,{180,179,228}},{1466206,156,180,true,{185}},
 {1047290,154,158,false,{128}},{87867631,267,270,false,{216}},{1780393,0,254,false,{292}}}
for _,q in ipairs(cases)do
 local w=assert(W.new_standard(q[1],true,true))
 local function choose()if w.creator.pending then local i=w.creator.pending.id;if not (q[4] and E.Creator.choose(w,i,'conserve')) then assert(E.Creator.choose(w,i,'observe')) end;E.Chronicle.collect(w) end end
 local r=E.RNG.for_biosphere(w);while w.meta.year<q[2]do E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state();choose()end
 local st=assert(T.start(w));while w.meta.year<q[3]do if st.phase=='seeking' then local a,b=T.advance_detached(w,function()return true end);w,st=assert(a,b),b else
 if st.phase=='choice' and st.choice_kind=='creator' then choose()elseif st.phase=='choice' and st.choice_kind=='community' then w=assert(T.resolve_community(w,st.choice_id,'delegate',function()return true end)) end;st=assert(T.start(w))end end
 local stamp=assert(E.Save.boundary_stamp(w));assert(E.Save.save(w,'civic-scenes'));local reload=assert(E.Save.load('civic-scenes'))
 local A=require "scripts.chronicle_evidence_art"
 local function paragraphs(ink)local a={} for i,z in ipairs(ink)do a[i]=z.text end return table.concat(a,"|")end
 for _,id in ipairs(q[5]) do
  local e=assert(find(w,id));local plate=A.pick(w,e)
  local function art(v) return v and table.concat({v.role,v.subject,v.place.biome,v.place.id,v.place.year,v.place.species,v.place.source_id,v.transition and v.transition.was or "",v.transition and v.transition.now or "",v.transition and v.transition.prior.year or ""},"/") or "sign" end
  assert(art(plate)==art(A.pick(reload,assert(find(reload,id)))))
  if id==179 or id==185 or id==292 or id==228 then
   assert(plate and plate.subject==e.society_id and plate.event_id==e.id)
   local place=plate.place;local snap=assert(require("scripts.society_origin").read(assert(find(w,place.source_id))))
   assert(place.year==snap.year and place.biome==snap.biome and place.id==snap.region_id and place.species==snap.species_id)
   if id==292 then assert(plate.role=="event" and place.year==e.year and place.id==e.region_id)
   else assert(plate.role=="origin" and e.region_id==0 and place.year<e.year) end
   if id==228 then
    assert(C.read(w,e).keep_original and plate.transition and plate.transition.now=="Наследственная монархия" and plate.transition.prior.year==147)
    assert(e.year==177 and plate.place.id==97 and plate.place.year==88 and plate.place.biome=="ocean")
    local missing=copy(w);remove(missing.civilization.politics.events,function(r)return r.year==147 and r.a_id==e.society_id and r.kind=="government" end);assert(not A.pick(missing,assert(find(missing,id))))
   end
   local damaged=copy(w);find(damaged,place.source_id).society_origin=nil;assert(not A.pick(damaged,assert(find(damaged,id))))
   local shifted=copy(w);shifted.planet.map.regions[place.id].biome="desert";assert(art(A.pick(shifted,assert(find(shifted,id))))==art(plate))
  else
   assert(not plate and e.region_id==0)
   if id==216 then
    local energy=assert(require("scripts.chronicle_discovery").read(w,e))
    assert(energy.field=="energy" and energy.body:find("топливо",1,true) and not energy.body:find("ниверситет",1,true))
   end
  end
  for _,width in ipairs{960,1200}do
   local i,b,m=view(w,e,width,before);local j,c,n=view(w,e,width,after)
   local k,d,r=view(reload,assert(find(reload,id)),width,after)
   assert(paragraphs(i)==paragraphs(j) and paragraphs(j)==paragraphs(k) and b==c and c==d and n==r)
   if plate then
    if id==292 then
     assert(n~=m and n:find("СРЕДА ДВУХ ОСНОВАНИЙ · ИЛЛЮСТРАЦИЯ",1,true)
       and n:find("РАСПАД · 239",1,true) and n:find("РЕГИОН 103 · СТЕПЬ",1,true)
       and n:find("РЕГИОН 19 · СТЕПЬ",1,true) and n:find("origin-portrait:",1,true)
       and n:find("ПОРТРЕТ НЕ ПОДТВЕРЖДЁН",1,true))
    else
     assert(n~=m and n:find(plate.caption,1,true) and n:find(plate.note,1,true) and n:find("РЕГИОН "..plate.place.id,1,true))
    end
    local safe={a_grasses=true,grove=true,archwood=true,firs=true,slate=true,a_stones=true,d_stones=true,f_fern=true,d_succulent=true,lacefern=true}
    if id==228 then assert(n:find("СМЕНА УСТРОЯ · УСЛОВНЫЕ ЗНАКИ",1,true) and n:find("НАСЛЕДСТВЕННАЯ",1,true) and n:find("С 147",1,true) and n:find("С 177",1,true) and n:find("ИЛЛЮСТРАЦИЯ",1,true)) end
    for icon in n:gmatch("sprite:([^|]+)")do assert(safe[icon],"unrecorded portrait/kit: "..icon)end
   elseif require("scripts.chronicle_engineering_art").pick(w,e) then
    assert(n~=m and n:find("ДО ОТКРЫТИЯ",1,true) and n:find("ДЕТАЛЬ ОСНАСТКИ · РЕК.",1,true))
    assert(n:find("МЕСТО И АВТОР ОТКРЫТИЯ НЕ ЗАПИСАНЫ",1,true))
   else assert(n==m and n:find("generic:"..id,1,true)) end
   print("ARCHIVE",q[1],id,e.year,width,art(plate));print("BEFORE",m);print("AFTER",n);io.flush()
   totals.placements=totals.placements+1
  end
  totals.pages=totals.pages+1
 end
 assert(stamp==E.Save.boundary_stamp(w) and stamp==E.Save.boundary_stamp(reload));totals.worlds=totals.worlds+1
end
assert(totals.worlds==5 and totals.pages==7 and totals.placements==14)
print("PASS",totals.worlds,totals.pages,totals.placements)
