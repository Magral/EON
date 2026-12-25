-- Opt-in editor. Its unit is a change in what somebody could do, not an adjective.
-- A passage owns its subject and dates. Only one composer can speak for this selection.
local Origin=require "scripts.society_origin"
local Pasture=require "scripts.chronicle_subsistence"
local P=require "scripts.chronicle_personal_thread"
local House=require "scripts.house_duties"
local Figures=require "scripts.figures_reader"
local Hands=require "scripts.figure_handoff_evidence"
local Projects=require "scripts.strategic_projects"
local Needs=require "scripts.settlement_needs"
local M={}
local function one(xs,match)
 local found
 for _,e in ipairs(xs or {})do if match(e) then if found then return end;found=e end end
 return found
end
local function dated(y) return type(y)=="number" and y>=1 and y%1==0 and y<math.huge end
local function entry(w,id)return one(w.chronicle.entries,function(q)return q.id==id end)end
local function journal(w,ref)return one(Projects.journal(w),function(q)return q.ref==ref end)end
local function put(t,s)if s and s~=""then t[#t+1]=s end end
local function proof(scope, a) return scope..":"..tostring(a) end
local function result(w,form,title,close,subject,at,refs,beats)
 if not dated(at) or at>w.meta.year or #beats<2 or #refs<2 then return end
 return {form=form,title=title,subject=subject,year=at,seed=w.meta.seed,refs=refs,
   text=table.concat(beats," ")..(close and (" "..close) or "")}
end
-- Compositions order attested beats by their relationship, not by seed or an
-- interchangeable opening phrase. A delivery may belong before the shortage,
-- but never gets promoted from a response to the cause of later recovery.
local arrangements={
 practice={"habit","place","new_use"},
 delayed_help={"delivery","shortage","later"},
 recovery={"shortage","delivery","later"},
 acquisition={"contrast","succession","work"},
 continuity={"first","transfer","again"},
 unfinished={"promise","first","limit"}
}
local function compose(w,form,title,subject,at,refs,shape,notes)
 local b={}
 for _,k in ipairs(arrangements[shape])do put(b,notes[k]) end
 return result(w,form,title,nil,subject,at,refs,b)
end
local place={ocean="в океане",wetland="среди болот",grassland="в степи",savanna="в саванне"}
local function habitat(w,id)
 local tech=entry(w,id)
 if not tech or not Pasture.read(w,tech) then return end
 local e=one(w.chronicle.entries,function(q)return q.society_id==tech.society_id and q.kind=="founding" and q.source=="civilization" and q.year<tech.year end)
 local f=e and Origin.read(e);if not f or not place[f.biome] then return end
 local where=place[f.biome]; local notes,title
 if f.subsistence=="aquatic" then
  title="То, что остаётся в воде"
  notes={habit=f.species_id=="filter_feeder" and "Пища фильтраторов — живая взвесь в воде." or "Вода кормила поселенцев с самого начала.",
    place=("Первое поселение возникло %s в %d-м."):format(where,f.year),
    new_use="Теперь на фильтрационных угодьях можно было получить прежнюю порцию пищи и оставить в воде больше живого корма."}
 elseif f.subsistence=="pastoral" then
  title="Время менять пастбище"
  notes={habit="Пастбища у общины менялись и раньше.",
   place=("Здесь, %s, община обосновалась в %d-м."):format(where,f.year),
   new_use="Новым был расчёт: теперь можно было выбирать не только куда идти за кормом, но и когда. На сухой земле верный срок сулил больше корма."}
 else return end
 return compose(w,"habit_change",title,f.society_id,tech.year,{proof("chapter",e.id),proof("chapter",tech.id)},"practice",notes)
end
local function shortfall(w,key)
 local row=one(w.chronicle[Needs.STATE_KEY] and w.chronicle[Needs.STATE_KEY].entries,function(q)return q.id==key end)
 local p=row and one(Needs.history(w),function(q)return q.id==key and q.kind=="confirmed_recovery"end)
 if not p then return end
 local d=p.responses and p.responses.delivery
 local first,last=p.first_shortfall.year,p.last_shortfall.year
 if last-first<3 then return end
 local refs={proof("need",p.id),proof("same-town-shortfall",p.actor.."/"..last),proof("same-town-full",p.actor.."/"..p.first_full.year),proof("same-town-full",p.actor.."/"..p.confirmed_full.year)}
 local ns={};local shape,title="recovery","Два сытых года"
 ns.shortage=("Два года подряд посёлку не хватало пищи: в %d-м и %d-м. Нехватку отметили и в %d-м."):format(first,first+1,last)
 if d then
  refs[#refs+1]=proof("delivery",d.quote_id)
  if d.year==last then
   title="Груз пришёл";shape="delayed_help"
   ns.delivery=("Пища от соседей добралась до посёлка в %d-м. Для посёлка это всё равно был голодный год."):format(last)
   ns.shortage=("Не первый: еды не хватало и в %d-м, и год спустя."):format(first)
  else
   ns.delivery=("Соседи прислали пищу в %d-м."):format(d.year)
  end
 end
 ns.later=("А вот в %d-м посёлку хватило еды. На следующий год — тоже."):format(p.first_full.year)
 -- Annual aggregate meets demand; does not show equitable individual shares.

 return compose(w,"expectation_outcome",title,p.actor,p.confirmed_full.year,refs,shape,ns)
end
local function duty(w,id,line_id,person_id)
 local d=P.read(w,line_id,person_id,id);if not d then return end
 local e=entry(w,id);local a=House.evidence(e)
 local final=entry(w,d.outcome)
 if not a or not final or final.year>w.meta.year then return end
 local line=one(Figures.lines(w),function(q)return q.id==line_id end);if not line then return end
 local people,parent=Hands.people(w,line);local who=people[person_id];local prev=d.predecessor and people[d.predecessor]
 if not who or who.person.name~=a.name then return end
 local actor=who.person.name;local ns={};local refs={proof("chapter",id),proof("chapter",final.id),proof("house",line_id)}
 local title,shape,form
 if a.family=="craft" then
  local c=journal(w,d.course_ref);if not c or not prev then return end
  title="Между уроком и мастерской";form="expectation_outcome";shape="acquisition"
  ns.contrast=("Учёба кончилась в %d-м, а мастерскую ещё предстояло оснастить."):format(c.year)
  ns.succession=("В роду «%s» за это дело сперва отвечал %s, затем %s."):format(line.name,prev.person.name,actor)
  ns.work=("В %d-м для мастерской взяли материалы из запасов посёлка. После переоснащения община могла производить больше."):format(e.year)
  refs[#refs+1]=proof("project",d.course_ref);refs[#refs+1]=proof("project",d.handoff_ref)
 else
  local route=e.data.measure.route
  if not route or (route.goods~="food" and route.goods~="materials") or (route.to_region~=e.region_id and route.from_region~=e.region_id) then return end
  local inbound=route.to_region==e.region_id
  local noun=route.goods=="food" and "пищей" or "материалами"
  local verb=inbound and "пришёл в посёлок" or "ушёл из посёлка"
  if d.earlier then
   local before=entry(w,d.earlier);if not before or not prev then return end
   title="Один путь, два имени";form="succession_consequence";shape="continuity"
   ns.first=("Первый груз с %s %s в %d-м. За обмен отвечал %s из рода «%s»."):format(noun,verb,before.year,prev.person.name,line.name)
   local kin=parent(who.index)==prev.index
   ns.transfer=kin and "Ко второй поставке дело перешло к взрослому ребёнку." or "Ко второй поставке дело перешло к другому члену рода."
   ns.again=("Второй груз прошёл тем же путём. Но в записи об обмене стоит уже другое имя: %s."):format(actor)
   refs[#refs+1]=proof("chapter",before.id);refs[#refs+1]=proof("project",d.handoff_ref)
  else
   title="Второй груз";form="expectation_outcome";shape="unfinished"
   ns.promise="Поставок должно было быть две."
   ns.first=("Груз с %s %s в %d-м. Обменом ведал %s из рода «%s»."):format(noun,verb,e.year,actor,line.name)
   if d.death_record then ns.first=ns.first.." Это был последний год его жизни.";refs[#refs+1]=proof("house-death",d.death_record) end
   ns.limit=("В %d-м срок истёк. Второй поставки по поручению не было."):format(final.year)
  end
 end
 local x=compose(w,form,title,line_id,final.year,refs,shape,ns)
 if x then x.terminal_id=final.id end
 return x
end
function M.read(w,selection)
 if type(w)~="table" or type(w.meta)~="table" or not dated(w.meta.year) or not w.chronicle or type(selection)~="table"
    or selection.seed~=w.meta.seed then return end
 if selection.kind=="technology" then return habitat(w,selection.id)
 elseif selection.kind=="civic_scene" then return require("scripts.chronicle_civic_scenes").read(w,entry(w,selection.id))
 elseif selection.kind=="settlement_need" then return shortfall(w,selection.id)
 elseif selection.kind=="paid_duty" then return duty(w,selection.id,selection.house,selection.person) end
end

-- Never tell an outcome on a payment page, even if both share its year.
-- The primary chapter remains readable if the linkage was pruned or ambiguous.
function M.chapter(w,event,project)
 if not (w and w.meta and w.chronicle and type(w.chronicle.entries)=="table" and type(event)=="table") then return end
 if event.kind=="government" or event.kind=="scientific_discovery" or event.kind=="revival" then return require("scripts.chronicle_civic_scenes").read(w,event) end
 if event.kind=="technology" then
  if event~=entry(w,event.id) then return end
  return habitat(w,event.id)
 end
 if (event.kind~="strategic_finished" and event.kind~="strategic_failed") or not project or not project.paid_entry
   or event~=entry(w,event.id) then return end
 local pay=project.paid_entry
 local a=House.evidence(pay)
 if not a or pay==event or pay.id>=event.id or pay.year>event.year or pay~=entry(w,pay.id) then return end
 local x=duty(w,pay.id,a.house,a.person)
 if x and x.year==event.year and x.terminal_id==event.id then return x end
end
-- Deterministic anthology selection, not a fictional bridge between unrelated records.
-- Count an anchor as spent only after a chapter is actually chosen. House membership alone
-- never consumes a different episode. No retries for novelty, and no fabricated padding.
function M.choose(w,keys,prefs)
 prefs=prefs or {};local candidates,by={},{}
 for _,k in ipairs(keys or {})do local x=M.read(w,k)
  if x and (not prefs.subject or x.subject==prefs.subject) and (not prefs.from or x.year>=prefs.from)
     and (not prefs.until_year or x.year<=prefs.until_year) then
    local ids={} for _,r in ipairs(x.refs)do if not r:match("^house:") and not r:match("^context:") then ids[#ids+1]=r end end
    table.sort(ids);local key=table.concat(ids,"|");local gone=false
    for _,r in ipairs(ids)do if prefs.spent and prefs.spent[r] then gone=true end end
    if not gone and not by[key] then
     by[key]=true;candidates[#candidates+1]={x=x,key=key,
       focus=(prefs.form==x.form and 4 or 0)+(prefs.previous_form~=x.form and 2 or 0)}
    end
  end
 end
 table.sort(candidates,function(a,b)
   if a.focus~=b.focus then return a.focus>b.focus end
   if a.x.year~=b.x.year then return a.x.year>b.x.year end
   return a.key<b.key
 end)
 if candidates[1] then return candidates[1].x end
end

-- The existing font, node scale and wrap width decide if the complete passage fits.
-- If not, leave the original text and controls untouched; no ellipsis or tiny font.
function M.fit(w,event,project,width,scale,room,measure_height)
 if type(width)~="number" or width<=0 or type(measure_height)~="function" then return end
 local x=M.chapter(w,event,project)
 if x and not x.keep_original then
  local h=measure_height(x.text,width/(scale*1.3))
  if type(h)=="number" and h>0 and math.ceil(h*scale*1.3)<=room then return x.text end
  if x.compact then
   h=measure_height(x.compact,width/(scale*1.3))
   if type(h)=="number" and h>0 and math.ceil(h*scale*1.3)<=room then return x.compact end
  end
 end
end
return M
