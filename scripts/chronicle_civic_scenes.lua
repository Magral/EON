-- Civic scenes are changes in how a polity works; no omniscient speaker.
-- Composition uses dated political continuity, means of production, or a gap
-- in settlement. Archive context is never proof of a trade, parent or motive.
local O=require "scripts.society_origin"
local Govt=require "scripts.chronicle_government"
local D=require "scripts.chronicle_discovery"
local Inherit=require "scripts.chronicle_inheritance"
local Pasture=require "scripts.chronicle_subsistence"
local M={}
local function good(n)return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
local function one(t,f)local out;for _,r in ipairs(t or {})do if type(r)=="table" and f(r)then if out then return end;out=r end end;return out end
local function exact(w,e)
 return w and w.meta and good(w.meta.year) and w.chronicle and w.civilization and type(e)=="table"
 and good(e.id) and good(e.year) and e.year<=w.meta.year and type(e.society_id)=="string" and #e.society_id>0
 and one(w.chronicle.entries,function(q)return q.id==e.id end)==e
end
local function interval(n,s,ss,ms)
 local d,t=n%10,n%100;return n.." "..(t>=11 and t<=14 and ms or d==1 and s or d>=2 and d<=4 and ss or ms)
end
local function years(n)return interval(n,"год","года","лет")end
local function members(n)return interval(n,"житель","жителя","жителей")end
local place={ocean="в океане",tundra="в тундре",boreal_forest="в хвойном лесу",temperate_forest="в умеренном лесу",
 rainforest="во влажном лесу",grassland="в степи",savanna="в саванне",desert="в пустыне",wetland="среди болот",alpine="в высокогорье"}
local function owner(w,e)
 return one(w.civilization.societies,function(a)return a.id==e.society_id end)
end
local function snapshot(w,e)
 local a=owner(w,e);if not a or a.name~=e.subject_name or not good(a.origin_year) or a.origin_year>e.year then return end
 local f=one(w.chronicle.entries,function(q)return q.source=="civilization" and q.kind=="founding" and q.society_id==a.id end)
 local h=f and O.read(f)
 if h and exact(w,f) and f.id<e.id and f.year==a.origin_year and f.subject_name==a.name and h.species_id==a.species_id and place[h.biome] then return h,f,a end
end
local function prior(w,e,kind,detail)
 local q=one(w.chronicle.entries,function(p)return p.source=="civilization" and p.kind==kind and p.society_id==e.society_id and p.detail==detail end)
 if q and exact(w,q) and q.subject_name==e.subject_name and q.id<e.id and q.year<e.year then return q end
end
local function page(w,e,form,title,old,body,refs)
 if not old or old==body then return end
 refs[#refs+1]="chapter:"..e.id
 return {year=e.year,seed=w.meta.seed,subject=e.society_id,title=title,text=body,form=form,refs=refs,terminal_id=e.id}
end
local function government(w,e)
 local s=Govt.past(w,e);if not s then return end
 local o,f=snapshot(w,e);if not f then return end
 local old=require("scripts.chronicle_view").detail(e,w)
 local gap=years(e.year-s.prior.year)
 local city="Город-государство";local crown="Наследственная монархия";local rep="Городская республика"
 local title,body;local refs={"chapter:"..s.prior.id,"context:founding:"..f.id}
 if s.now==city and s.was=="Совет старейшин" then
  title="От совета к городу"
  local bio=one(w.chronicle.entries,function(q)return q.source=="civilization" and q.kind=="scientific_discovery"
    and q.society_id==e.society_id and q.detail=="Устойчивая агротехника" and q.year==e.year end)
  local a=owner(w,e)
  local native=bio and one(w.civilization.science and w.civilization.science.events,function(q)return q.domain=="science"
    and q.kind==bio.kind and q.civilization_id==a.id and q.detail==bio.detail and q.year==bio.year and q.region_id==0 end)
  if bio and exact(w,bio) and bio.id<e.id and bio.region_id==0 and bio.subject_name==e.subject_name and native
    and a.science and a.science.discoveries and a.science.discoveries.biology==e.year then
   body=("У общины «%s» в один год переменились и хозяйство, и власть. Из той же меры корма можно было получить больше пищи. Совет старейшин, правивший с %d-го, уступил место городу-государству."):format(s.label,s.prior.year)
   refs[#refs+1]="context:discovery:"..bio.id
  else
   body=("Первые жители общины «%s» осели %s. В %d-м власть перешла к совету старейшин. Он правил %s, прежде чем уступить место городу-государству."):format(s.label,place[o.biome],s.prior.year,gap)
  end
 elseif s.now==crown and s.was==rep then
  title="Кому достанется власть"
  body=("Ещё в %d-м город стал республикой. Этот порядок продержался %s. Теперь появился ответ на вопрос, кому достанется престол: власть стала переходить по наследству."):format(s.prior.year,gap)
 elseif s.now==crown and s.was==city and s.from=="Совет старейшин" then
  title="После совета"
  body=("Сначала правил совет старейшин. В %d-м его сменил город-государство. Этот порядок держался %s. Теперь власть передают по наследству."):format(s.prior.year,gap)
 elseif s.now==rep and s.was==city and s.from=="Совет старейшин" then
  title="Жизнь после совета"
  body=("Старейшины уступили место городу-государству в %d-м. %s жители прожили при этом порядке. Теперь у города другой строй: он стал республикой."):format(s.prior.year,gap)
 else return end
 local p=page(w,e,"order_change",title,old,body,refs)
 -- Later republic/crown pages already tell the same history well. Replacing
 -- those would be wording churn, not a richer account. Keep trial text offscreen.
 if p and s.now~=city then p.keep_original=true
 elseif p then p.compact="Совет старейшин уступил место городу-государству." end
 return p
end
local function discovery(w,e)
 if e.source~="civilization" or e.region_id~=0 then return end
 local o,f,a=snapshot(w,e);if not f then return end
 local actual=one(w.civilization.science and w.civilization.science.events,function(q)return q.domain=="science" and q.kind=="scientific_discovery"
  and q.civilization_id==a.id and q.year==e.year and q.detail==e.detail end)
 if not actual or actual.region_id~=0 then return end
 if one(w.chronicle.entries,function(q)return q.source=="civilization" and q.kind==e.kind and q.society_id==a.id and q.detail==e.detail end)~=e then return end
 local d=D.read(w,e)
 local field=d and d.field or e.detail=="Устойчивая агротехника" and "biology"
 if not field or not a.science or not a.science.discoveries or a.science.discoveries[field]~=e.year then return end
 local refs={"context:founding:"..f.id};local before=d and d.body or require("scripts.chronicle_view").detail(e,w)
 local title,body
 if field=="biology" then
  local info=require("scripts.civic_technology_rules").subsistence[o.subsistence];local tech=info and prior(w,e,"technology",info.technology)
  if not tech or not Pasture.read(w,tech) then return end
  refs[#refs+1]="context:practice:"..tech.id
  if o.subsistence=="aquatic" then
   local label=require("scripts.species_names").society(w,a):gsub("^Общество: ","")
   title="Что останется от улова";body=("У общины «%s» фильтрационные угодья были уже в %d-м. Там из воды брали живой корм. Теперь из такого же улова можно было получить больше пищи."):format(label,tech.year)
  else
   title="Когда пастбище то же";body=("Сезон для выпаса здесь научились выбирать в %d-м. Теперь изменилось другое: даже если удавалось собрать столько же корма, его могло хватить на большее."):format(tech.year)
  end
 elseif field=="engineering" then
  local metal=prior(w,e,"technology","Металлургия");local tools=metal or prior(w,e,"technology","Ранние орудия");if not tools then return end
  refs[#refs+1]="context:tools:"..tools.id
  title="Цена того же запаса"
  local lead=metal and ("Металлургией здесь владели с %d-го."):format(metal.year) or ("Ранние орудия в летописи этой общины появляются в %d-м."):format(tools.year)
  body=lead.." Новое открытие измерялось не запасами, а тем, на что их хватит: та же доля материалов, отданная мастерским, теперь могла сильнее увеличить производство."
 -- A society-wide energy result cannot be placed at an earlier university.
 -- Without an energy-specific predecessor, leave the original discovery untouched.
 else return end
 return page(w,e,"means_and_limit",title,before,body,refs)
end
local function revival(w,e)
 local h=Inherit.read(w,e);if not h or not h.new or not h.link then return end
 local first,last=O.read(h.old),O.read(h.new)
 if not first or not last or not place[first.biome] or not place[last.biome] then return end
 local old=owner(w,h.link);if not old then return end
 local same=false;for _,r in ipairs(old.heritage.sites)do if r==e.region_id then same=true end end
 local at=place[last.biome]
 local endline=same and "Поселились на месте одного из опустевших посёлков. Уцелела и часть прежних знаний."
   or "Место было другим, но начинать с нуля не пришлось: сохранилась часть прежних знаний."
 local count=members(last.headcount)
 local body=("Прежнее общество распалось в %d-м. Через %s %s возник посёлок того же вида. В первой записи — %s. %s"):format(h.link.year,years(e.year-h.link.year),at,count,endline)
 return page(w,e,"place_after_loss","Что уцелело",h.body,body,{"chapter:"..h.link.id,"context:founding:"..h.old.id,"context:founding:"..h.new.id})
end
function M.read(w,e)
 if not exact(w,e) then return end
 if e.kind=="government" then return government(w,e) elseif e.kind=="scientific_discovery" then return discovery(w,e)
 elseif e.kind=="revival" then return revival(w,e) end
end
-- Keep an existing stronger specialised chapter ahead of the optional scene.
function M.original(w,e)
 if e.kind=="revival" then local p=Inherit.read(w,e);return p and p.body end
 if e.kind=="scientific_discovery" then local p=D.read(w,e);if p then return p.body end end
 return require("scripts.chronicle_view").detail(e,w)
end
return M
