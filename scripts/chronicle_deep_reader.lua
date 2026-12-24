-- Read-only pages. Past conditions come from dated receipts, never from today's landscape.
local Origin=require "scripts.society_origin"
local V=require "scripts.chronicle_view"
local R=require "scripts.situation_rule_catalog"
local N=require "scripts.species_names"
local F=require "scripts.figures_reader"
local M={}
local Lives=require "scripts.chronicle_work_lives"
local Epoch=require "scripts.chronicle_late_era"
local places={ocean="в океане",tundra="в тундре",boreal_forest="в хвойном лесу",temperate_forest="в лесу",rainforest="во влажном лесу",grassland="в степи",savanna="в саванне",desert="в пустыне",wetland="среди болот",alpine="в горах"}
local function span(n)
 local words={[1]="один",[2]="два",[3]="три",[4]="четыре",[5]="пять",[6]="шесть",[7]="семь",[8]="восемь",[9]="девять",[10]="десять",[15]="пятнадцать"}
 local a,b=n%10,n%100;return (words[n] or tostring(n)).." "..((b>=11 and b<=14) and "лет" or a==1 and "год" or a>=2 and a<=4 and "года" or "лет")
end
local function pos(n)return type(n)=="number" and n%1==0 and n>=1 and n<math.huge end
local function one(t,p)local h;for _,q in ipairs(t or {})do if type(q)=="table" and p(q)then if h then return end;h=q end end;return h end
local function kept(w,e)return pos(e.id) and one(w.chronicle.entries,function(q)return q.id==e.id end)==e end
local function native(w,e)
 local src=e.source;local rows=src=="civilization" and w.civilization.events or src=="politics" and w.civilization.politics.events or src=="lifecycle" and w.chronicle.lifecycle_events
 return one(rows,function(q)return q.kind==e.kind and q.year==e.year and e.society_id==(q.civilization_id or q.a_id)
  and (q.region_id or 0)==e.region_id and q.detail==e.detail and (src~="politics" or type(q.a_id)=="string" and type(q.b_id)=="string" and q.a_id~=q.b_id and q.a_id.."|"..q.b_id==e.ref)end)
end
local function earlier(w,e,soc,kind,filter)
 local found,tie
 for _,q in ipairs(w.chronicle.entries)do if q.kind==kind and q.society_id==soc and pos(q.year) and pos(q.id) and q.year<e.year and q.id<e.id and (not filter or filter(q))then
  if not found or found.year<q.year then found,tie=q,false elseif found.year==q.year then tie=true end
 end end
 return found and not tie and kept(w,found) and (native(w,found) or found.source=='civilization' and kind=='founding' and Origin.read(found)) and found or nil
end
local function resident(w,e)
 local h=Origin.read(e);local n=h and F.founding_target(w,e.id)
 if not(h and n and n.event_id==e.id and n.family and n.founder and places[h.biome])then return end
 local actor=one(w.civilization.societies,function(a)return a.id==e.society_id end)
 if not(actor and actor.species_id==h.species_id and actor.origin_year==e.year)then return end
 local data=N.find(w,h.species_id);local forms=data and N.forms(w.meta.seed,data);if not forms then return end
 return ("Первый посёлок %s стоял %s. Среди его жителей был %s: с этого имени начинается род «%s»."):format(forms[2],places[h.biome],n.founder,n.family),h
end
local function era(w,e)
 local m=V.society_milestone(w,e);if not(m and m.from=="Локальные практики" and m.to=="Механические сети")then return end
 local f=earlier(w,e,e.society_id,"founding");local opening,h;if f then opening,h=resident(w,f)end;if not opening then return end
 local towns=earlier(w,e,e.society_id,"settlement",function(q)return q.detail=="expansion"end)
 local exp=towns and R.observation(towns);local t=earlier(w,e,e.society_id,"technology",function(x)return x.detail=="Городское хозяйство"end)
 if not(exp and exp.rule_id=="settlement_expansion" and places[exp.site.biome] and exp.after.source.population>0 and exp.after.founded.food>0 and exp.after.founded.materials>0 and t and f.year<towns.year and towns.year<t.year)then return end
 return {title="Дорога от первого посёлка",ids={f.id,towns.id,t.id,e.id},paragraphs={
  opening.." Позже одна из общин разделилась. Историю тех, кто ушёл, можно прочитать даже по тому, сколько пищи осталось у тех, кто не тронулся с места.",
  ("Новый посёлок возник %s. В путь взяли почти четверть съестных припасов прежнего посёлка и немного материала для работ. Старый посёлок при этом не опустел. Там осталось больше трёх четвертей жителей, и им тоже предстояло кормиться."):format(places[exp.site.biome]),
  ("Позднее они освоили городское хозяйство. Но и это ещё не означало, что начался век машин. Между этими событиями прошло %s. К началу новой эпохи здесь уже хватало и производства, и доступной энергии, чтобы поддерживать механические сети."):format(e.year-t.year>50 and e.year-t.year<60 and "больше полувека" or span(e.year-t.year))
 }}
end
local function rebirth(w,e)
 local d=require("scripts.chronicle_inheritance").read(w,e);if not(d and d.old and d.new and d.link and d.old.region_id~=d.new.region_id)then return end
 local start,h=resident(w,d.old);local new=Origin.read(d.new);if not(start and h and new)then return end
 local lean=earlier(w,d.link,d.old.society_id,"decline",function(q)return q.detail=="голод"end)
 local abandoned=one(w.chronicle.entries,function(q)return q.kind=="abandoned" and q.source=="civilization" and q.society_id==d.old.society_id and q.region_id==d.old.region_id and q.year==d.link.year and q.id<d.link.id and q.detail=="population collapse" end)
 if not(lean and lean.year>d.old.year and abandoned and kept(w,abandoned) and native(w,abandoned) and places[new.biome])then return end
 return {title="Что пережило старый посёлок",ids={d.old.id,lean.id,abandoned.id,d.link.id,d.new.id,e.id},paragraphs={
  start.." Имя рода осталось в летописи и тогда, когда не стало самого посёлка.",
  ("В годы голода поселение ещё держалось. Между записью о голоде и последним годом поселения прошло %s. Затем опустело место, где жили первые поселенцы. В тот же год распалось и само общество."):format(span(d.link.year-lean.year)),
  ("Через %s посёлок того же вида появился %s, на другом участке. Новым жителям досталась часть знаний распавшейся общины. Можно вести историю от одного поселения к другому, даже когда нельзя провести родственную черту от одного имени к другому."):format(span(e.year-d.link.year),places[new.biome])
 }}
end
local function pair(x,y,a,b)return x~=y and (x==a and y==b or x==b and y==a)end
local function peace(w,e,q)
 if e.detail~="истощение и прекращение войны"then return end
 local war=earlier(w,e,e.society_id,"war",function(x)return x.ref==e.ref end)
 if not(war and war.detail=="пограничное противостояние")then return end
 -- Any later intervening peace makes this an ambiguous war, not an eight-year continuous one.
 for _,x in ipairs(w.civilization.politics.events)do if x~=q and (x.kind=="peace" or x.kind=="war") and pair(x.a_id,x.b_id,q.a_id,q.b_id) and x.year>war.year and x.year<=e.year then return end end
 local sa=one(w.civilization.societies,function(x)return x.id==q.a_id end);local sb=one(w.civilization.societies,function(x)return x.id==q.b_id end)
 if not(sa and sb)then return end
 local a,b=N.society(w,sa),N.society(w,sb);if not(a and b)then return end;a,b=a:gsub("^Общество: ",""),b:gsub("^Общество: ","")
 if a==b then return end
 local best,key,year,amb
 for _,r in ipairs(w.civilization.politics.trade_routes or {}) do
  if pos(r.year) and r.year<war.year and pair(r.a_civilization_id,r.b_civilization_id,q.a_id,q.b_id)then
   local ps=R.trade_postings(r);local f,m=ps[1],ps[2]
   if f and m and f.resource=="food" and m.resource=="materials"then
    local x,y=f.actors[1],f.actors[2];local x1,y1=m.actors[1],m.actors[2]
    local ta=one(w.civilization.settlements,function(v)return v.id==x.id and v.region_id==x.region_id end)
    local tb=one(w.civilization.settlements,function(v)return v.id==y.id and v.region_id==y.region_id end)
    if ta and tb and pair(ta.civilization_id,tb.civilization_id,q.a_id,q.b_id) and ((x.id==x1.id and y.id==y1.id and x.region_id==x1.region_id and y.region_id==y1.region_id) or (x.id==y1.id and y.id==x1.id and x.region_id==y1.region_id and y.region_id==x1.region_id))then
     local k=x.id.."|"..y.id
     if not year or r.year>year or r.year==year and k<key then year,key,best,amb=r.year,k,{f,m},false elseif r.year==year and k==key then amb=true end
    end
   end
  end
 end
 if not best or amb then return end
 local opposite=best[1].actors[1].id~=best[2].actors[1].id
 return {title="По разные стороны одной границы",ids={war.id,e.id},trade_year=year,paragraphs={
  ("До того как «%s» и «%s» стали противниками, между двумя их поселениями прошёл обмен. Из одного посёлка передали пищу. %s Граница между двумя обществами не помешала соседям поделиться запасами."):format(a,b,opposite and "Обратно отправились материалы." or "Вместе с пищей туда же отправились материалы."),
  "Позднее пограничный спор перерос в войну. Могло случиться, что у одних осталось лишнее, а другим не хватало пищи. Раньше это был повод для обмена. Теперь соседи стояли по разные стороны, и обычный обмен между ними был закрыт.",
  ("Война закончилась, когда обе стороны оказались истощены. От начала войны до мира прошло %s. С миром у поселений вернулось право торговать. Однако мирный договор и груз с пищей не одно и то же. Для новой поставки по-прежнему нужны были излишки у одних и нужда у других."):format(span(e.year-war.year))
 }}
end
function M.read(w,e)
 if type(e)~="table" or not(w and w.meta and w.civilization and w.civilization.politics and w.chronicle and pos(e.year) and e.year<=w.meta.year and w.planet and kept(w,e))then return end
 if Lives.kind(e)then return Lives.read(w,e)end
 if Epoch.kind(e)then return Epoch.read(w,e)end
 if not((e.kind=="era_transition" or e.kind=="revival") and e.source=="civilization" or e.kind=="peace" and e.source=="politics")then return end
 if e.source=='civilization' and e.kind=='revival' then return rebirth(w,e)end;local q=native(w,e);if not q then return end
 if e.kind=="era_transition"then return era(w,e)else return peace(w,e,q)end
end

local function same(s,q)
 return q and q.world==s.world and q.slot==s.world_index and s.history_event==q.event.id and s.view=="history"
 and not(s.figure_line or s.story_open or s.creator_modal or s.projects_sheet or s.legacy_modal or s.history_paid_origin or s.story_wait)
end
function M.clear(s)
 s.deep_chapter,s.deep_offer,s.deep_hit,s.deep_gesture=nil,nil,nil,nil
end
function M.frame(s)
 s.deep_offer,s.deep_hit=nil,nil
 if not same(s,s.deep_chapter)then M.clear(s)end
end
function M.action(s,id)
 local q=s.deep_offer;if not(same(s,q) and V.links(s.world,q.event.id)==q.event)then return false end
 local open=s.deep_chapter
 if id=="deep_chapter_toggle" then if not open then s.house_arc_read=nil end;s.deep_chapter=not open and {world=q.world,slot=q.slot,event=q.event,page=1} or nil
 elseif (id=="deep_chapter_next" or id=="deep_chapter_prev") and same(s,open) and open.event==q.event then
  local index=open.page+(id=="deep_chapter_next" and 1 or -1)
  if index<1 or index>q.pages then return false end;open.page=index
 else return false end
 s.scene_dirty=true;return true
end
function M.swipe(s,a)
 if not(same(s,s.deep_chapter) and same(s,s.deep_offer) and s.deep_offer.pages>1 and s.deep_hit and a.y)then return false end
 if a.pressed then
  if gui.pick_node(s.deep_hit,a.x,a.y)then s.deep_gesture={y=a.y};return true end
 elseif s.deep_gesture then
  if a.released then local dy=a.y-s.deep_gesture.y;s.deep_gesture=nil
   if math.abs(dy)>36 then M.action(s,dy>0 and "deep_chapter_next" or "deep_chapter_prev")end
  end
  return true
 end
 return false
end
-- Whole sentences stay together. The complete chapter fits in the fixed area or
-- is split vertically; never reduce the type further to squeeze the last line.
function M.pages(d,width,measure)
 local pages={{}};local used=0
 for _,p in ipairs(d.paragraphs)do
  local h=measure(p,width)
  if h>219 then return end -- conservative fallback for exceptionally narrow layouts
  if used>0 and used+h+10>219 then pages[#pages+1]={};used=0 end
  local page=pages[#pages];page[#page+1]={text=p,height=h};used=used+h+10
 end
 return pages
end
function M.panel(s,e,box,u)
 if not(s.view=="history" and s.history_event==e.id and box.w>=890 and (Lives.kind(e) or Epoch.kind(e) or e.kind=="era_transition" or e.kind=="revival" or e.kind=="peace")) then return end
 local d=M.read(s.world,e);if not d then return end
 local scale=.59;local size=scale*1.3
 local pages=M.pages(d,box.tw-14,function(p,w)
  return math.ceil(resource.get_text_metrics(gui.get_font_resource("default"),p,{width=w/size,line_break=true,leading=1}).height*size)+2
 end)
 if not pages then return end
 s.deep_offer={world=s.world,slot=s.world_index,event=e,pages=#pages}
 if not same(s,s.deep_offer)then s.deep_offer=nil;return end
 local a=s.deep_chapter;local opened=same(s,a) and a.event==e
 u.button(s,box.right-(s.house_arc_offer and 242 or 78),box.top,150,29,opened and "К СОБЫТИЮ" or "ЧИТАТЬ ГЛАВУ","deep_chapter_toggle",false)
 if not opened then return end
 local i=math.min(#pages,math.max(1,a.page));a.page=i
 local top=box.top-89
 u.label(s,box.x,box.top-56,d.title,.70,u.ink)
 if #pages>1 then
  u.label(s,box.x,box.top-322,("ТЕКСТ  %d / %d"):format(i,#pages),.48,u.ink)
  if i>1 then u.button(s,box.x-100,box.top-322,90,25,"ВЫШЕ","deep_chapter_prev",false)end
  if i<#pages then u.button(s,box.x+100,box.top-322,90,25,"НИЖЕ","deep_chapter_next",false)end
  s.deep_hit=u.hit(s,box.x,box.top-195,box.tw,222)
 end
 for _,r in ipairs(pages[i])do
  u.line(s,box.x-(box.tw-14)*.5,top,box.tw-14,r.text,scale,r.height);top=top-r.height-10
 end
 return true
end
return M
