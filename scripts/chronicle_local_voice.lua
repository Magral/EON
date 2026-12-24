-- Ordinary history reader: the text follows the *kind of evidence*, not a random
-- opening or a predetermined plot. Annual policy predicates are used only for
-- consequences guaranteed by that dated transition, never as personal deeds.
local Origin=require "scripts.society_origin"
local Names=require "scripts.species_names"
local Tech=require "scripts.civic_technology_rules"
local M={}
local places={ocean="в океане",tundra="в тундре",boreal_forest="в хвойном лесу",temperate_forest="в лесу",
 rainforest="во влажном лесу",grassland="в степи",savanna="в саванне",desert="в пустыне",wetland="среди болот",alpine="в высокогорье"}
local civic={technology=true,scientific_discovery=true,abandoned=true,collapse=true,green_movement=true}
local function pos(n)return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
local function one(t,p)local a;for _,v in ipairs(t or {})do if type(v)=="table" and p(v)then if a then return end;a=v end end;return a end
local function kept(w,e)return pos(e.id) and one(w.chronicle.entries,function(q)return q.id==e.id end)==e end
function M.kind(e)return e and (e.source=="civilization" and civic[e.kind] or e.source=="lifecycle" and (e.kind=="decline" or e.kind=="flourishing") or e.source=="politics" and (e.kind=="war" or e.kind=="peace"))end
local function native(w,e)
 local s=e.source;local id=e.society_id
 local t=s=="civilization" and w.civilization.events or s=="lifecycle" and w.chronicle.lifecycle_events or (w.civilization.politics or {}).events
 local x=one(t,function(q)return (q.civilization_id or q.a_id)==id and q.kind==e.kind and q.year==e.year and (q.region_id or 0)==e.region_id and (s~="politics" or type(q.a_id)=="string" and type(q.b_id)=="string" and q.a_id.."|"..q.b_id==e.ref)end)
 if x and x.detail==e.detail then return x end
end
local function earlier(w,e,source,kind,p)
 return one(w.chronicle.entries,function(q)return q.source==source and q.kind==kind and q.society_id==e.society_id and pos(q.id) and pos(q.year) and q.id<e.id and q.year<e.year and p(q)end)
end
local function object(w,id)return one(w.civilization.societies,function(q)return q.id==id end)end
local function background(w,e)
 local p=object(w,e.society_id);if not p or not(p.name==e.subject_name and pos(p.origin_year) and p.origin_year<e.year)then return end
 local f=earlier(w,e,"civilization","founding",function(q)return true end);local o=f and Origin.read(f)
 if not(o and kept(w,f) and f.subject_name==p.name and f.year==p.origin_year and o.species_id==p.species_id and places[o.biome])then return end
 local taxon=one(w.planet.biosphere.species,function(t)return t.id==o.species_id end)
 if not taxon then return end
 local names=Names.forms(w.meta.seed,taxon);if not names then return end
 return {society=p,origin=f,snapshot=o,place=places[o.biome],role=Names.role(taxon),people=names[1],of=names[2],taxon=taxon}
end
-- Stable expression of subsistence in historical time. A preference is not a
-- record of the meal, an occupation, or the present environment of every town.
local function beginnings(c)
 local h=c.snapshot
 if h.subsistence=="aquatic"then return ("Первый посёлок %s кормила вода."):format(c.of) end
 if h.subsistence=="pastoral"then return ("Первые поселенцы %s меняли пастбища в поисках корма."):format(c.place) end
 return ("Первый посёлок %s возник %s."):format(c.of,c.place)
end
local function latest(w,e,source,kind,p)
 local last,tie
 for _,x in ipairs(w.chronicle.entries)do if x.source==source and x.kind==kind and x.society_id==e.society_id and pos(x.id) and pos(x.year) and x.id<e.id and x.year<e.year and p(x)then
  if not last or x.year>last.year then last,tie=x,false elseif x.year==last.year then tie=true end
 end end
 if last and not tie and kept(w,last) and native(w,last)then return last end
end
local function new_town(w,e)
 local q=latest(w,e,"civilization","settlement",function(p)return p.detail=="expansion"end)
 local s=q and require("scripts.situation_rule_catalog").observation(q)
 if s and s.rule_id=="settlement_expansion" and s.after.founded.food>0 and s.before.source.food>s.after.source.food and places[s.site.biome]then return q,s end
end
local function technology(w,e,c,ref)
 local p,h=c.society,c.snapshot;local idx,tech
 for i,t in ipairs(Tech.list)do local id,name=Tech.native_outcome({subsistence=h.subsistence},t);if name==e.detail and p.technologies[i]==id then idx,tech=i,t end end
 if not idx or e.region_id~=0 or e.ref and e.ref~="" then return end -- a paid project can have its own, better account
 if idx==1 then
  if h.subsistence=="aquatic" then return "harvest_in_water",beginnings(c),"С появлением орудий из воды можно было брать меньше живого корма, не уменьшая порции пищи. Новыми были орудия, а не сама добыча." end
  if h.subsistence=="pastoral" then return "harvest_at_pasture",beginnings(c),"Первые орудия не создавали нового пастбища, но могли прибавить еды из того, что удавалось собрать на прежнем." end
  return "new_reach",beginnings(c),"С появлением первых орудий того же сбора могло хватить на большее число жителей. Тратиться пришлось сразу: на орудия пошла часть запасённых материалов."
 end
 local prev=Tech.list[idx-1];local _,previous=Tech.native_outcome({subsistence=h.subsistence},prev)
 local q=earlier(w,e,"civilization","technology",function(x)return x.detail==previous end)
 if not(q and kept(w,q) and native(w,q))then return end;ref[#ref+1]=q.id
 if idx==2 and h.subsistence=="general"then
  return "means",("В летописи %s орудия появились раньше земледелия."):format(c.of),
    "Теперь пищу можно было не только собирать, но и выращивать. Запасы материалов уже пошли в дело; будущего урожая в них пока не было."
 elseif idx==3 then
  if h.subsistence=="pastoral"then
   return "finite_deposit","Пастбища община уже умела менять по сезону. С залежью было иначе: то, что из неё взяли, само не возвращалось.","Металлургия позволила добывать за год больше минералов, пока они ещё оставались в земле."
  elseif h.subsistence=="aquatic" then
   return "water_and_stone","Фильтровать воду здесь научились раньше, чем обрабатывать металл.","Теперь из залежей можно было добывать больше минералов за то же время. Богаче от этого сама залежь не становилась."
  end
  return "different_limit","Выращивать пищу здесь научились раньше, чем обрабатывать металл.","С освоением металла за год можно было добывать больше минералов, пока залежь не иссякла."
 elseif idx==4 then
  local t,r=new_town(w,e)
  if t then ref[#ref+1]=t.id
   return "provisions_to_city",("В новый посёлок %s переселенцы взяли часть пищи из прежнего дома."):format(places[r.site.biome]),"Теперь понадобился другой запас: на устройство городского хозяйства община выделила материалы."
  end
  return "sequence","Обрабатывать металл здесь умели и прежде.","Следующий шаг потребовал не одних знаний: на устройство городского хозяйства община выделила материалы из своих запасов." end
end
local pressures={["голод"]="жителям не хватало пищи",["разрушение среды"]="среда вокруг поселений была нарушена",["загрязнение"]="окрестности поселений были загрязнены",["энергетический кризис"]="энергии не хватало",["социальная нестабильность"]="прежняя устойчивость общества пошатнулась",["сокращение населения"]="жителей стало меньше"}
local function lifecycle(w,e,c,ref)
 if e.region_id~=0 then return end
 if e.kind=="flourishing" and e.detail=="устойчивое снабжение и стабильность" then
  local h=c.snapshot
  local f=require("scripts.figures_reader").founding_target(w,c.origin.id)
  local start=f and f.event_id==c.origin.id and f.founder and ("Среди первых жителей %s был %s."):format(c.place,f.founder) or beginnings(c)
  return "duration",start,"Теперь жителей больше, чем в год основания. Не один удачный сезон привёл общину к расцвету: снабжение и устойчивость держались не меньше десяти лет подряд."
 elseif e.kind=="decline" then
  local facts={};for q in e.detail:gmatch("[^,]+")do local t=pressures[(q:gsub("^ +",""))];if not t then return end;facts[#facts+1]=t end
  if #facts==0 then return end
  return "stress_and_witness",("Тяжёлые годы у %s шли один за другим."):format(c.of),
    "На третий год беда была вполне осязаемой: "..table.concat(facts,", ").."."
 end
end
local function science(w,e,c,ref)
 local s=c.society.science;if not s or e.region_id~=0 then return end
 if e.kind=="scientific_discovery" and e.detail=="Устойчивая агротехника" and s.discoveries and s.discoveries.biology==e.year then
  return "yield",("Чтобы накормить %s, стало необязательно брать у живой среды больше, чем прежде."):format(c.of),"Новый способ давал больше пищи из уже собранного."
 elseif e.kind=="green_movement" and e.detail=="Экологическое движение получило влияние"then
  return "social_shift","У движения за сохранение среды появился вес.",
    "Оно могло изменить то, как в поселениях будут обращаться с землёй. Но от самого решения ни залежи не пополнились, ни урожаи не выросли."

 end
end
local function abandonment(w,e,c,ref)
 if e.detail~="population collapse"then return end
 if e.kind=="abandoned" and e.region_id==c.snapshot.region_id then
  local prev=latest(w,e,"lifecycle","decline",function(x)return x.detail=="голод"end)
  if prev then ref[#ref+1]=prev.id
    return "lean_before_empty",("Сперва в летописи %s появился голод."):format(c.of),("Позже опустел их первый посёлок %s. Там, где начиналась история общины, больше не осталось жителей."):format(c.place)
  end
  return "empty_origin",("Когда %s обосновались %s, здесь был их первый посёлок."):format(c.people,c.place),"Теперь в нём нет жителей."
 elseif e.kind=="collapse" and e.region_id==0 then
  local q=one(w.chronicle.entries,function(x)return x.source=="civilization" and x.kind=="abandoned" and x.id<e.id and x.year==e.year and x.society_id==e.society_id and x.region_id==c.snapshot.region_id end)
  if q and kept(w,q) and native(w,q)then ref[#ref+1]=q.id;return "site_to_society",
    ("В тот же год опустел посёлок %s, где начиналась история этой общины."):format(c.place),"На этот раз оборвалась не только история одного поселения: прежнее общество распалось." end
 end
end
function M.read(w,e)
 if not(M.kind(e) and pos(e.year) and w and w.meta and pos(w.meta.year) and e.year<=w.meta.year and w.chronicle and w.civilization and w.planet and w.planet.biosphere and kept(w,e))then return end
 local receipt=native(w,e);if not receipt then return end
 local c=background(w,e)
 if not c and e.source=="politics" then local p=object(w,e.society_id);if p and p.name==e.subject_name and pos(p.origin_year) and p.origin_year<=e.year then c={society=p}end end
 if not c then return end
 local refs=c.origin and {c.origin.id} or {};local form,a,b
 if e.source=="lifecycle" then form,a,b=lifecycle(w,e,c,refs)
 elseif e.source=="politics"then
  local other=object(w,receipt.b_id)
  if not(other and other.id~=c.society.id and pos(other.origin_year) and other.origin_year<=e.year)then return end
  local n1,n2=Names.society(w,c.society),Names.society(w,other)
  if not(n1 and n2 and n1~=n2)then return end
  n1,n2=n1:gsub("^Общество: ",""),n2:gsub("^Общество: ","")
  if e.kind=="war" and e.detail=="пограничное противостояние"then form,a,b="border",("На общей границе «%s» и «%s» началась война."):format(n1,n2),"Даже если у одного посёлка останется излишек, обычный обмен с соседями по ту сторону границы теперь закрыт."
  elseif e.kind=="peace" and e.detail=="истощение и прекращение войны"then
   local prior=earlier(w,e,"politics","war",function(x)return x.ref==e.ref end)
   if prior and kept(w,prior) and native(w,prior)then refs[#refs+1]=prior.id;form,a,b="ceasefire",("«%s» и «%s» прекратили войну."):format(n1,n2),"До сих пор каждый новый год войны уносил жителей и часть их припасов с обеих сторон. Теперь эта убыль могла прекратиться. Мир ещё не был союзом." end
  end
 elseif e.kind=="technology"then form,a,b=technology(w,e,c,refs)
 elseif e.kind=="collapse" or e.kind=="abandoned"then form,a,b=abandonment(w,e,c,refs)
 else form,a,b=science(w,e,c,refs)end
 if not(form and a)then return end
 refs[#refs+1]=e.id
 return {text=a..(b and " "..b or ""),form=form,refs=refs,id=e.id,historic_species=c.snapshot and c.snapshot.species_id,origin=c.origin and c.origin.id}
end
function M.fit(w,e,width,scale,measure)
 if type(measure)~="function" or type(width)~="number" or width<310 then return end
 local x=M.read(w,e);if not x then return end
 if math.ceil(measure(x.text,width/(scale*1.3))*scale*1.3)<=77 then return x.text,x end
end
return M
