-- Alternate reading of a *completed* chapter. A shared birthplace, phenotype,
-- project offer or surname does not connect one person's life to another.
local Figures=require "scripts.figures_reader"
local Kin=require "scripts.figure_kin_story"
local Deed=require "scripts.house_duties"
local Projects=require "scripts.chronicle_project_result"
local Pact=require "scripts.chronicle_passage_result"
local Birthplace=require "scripts.society_origin"
local M={}
local function ordinal(n)return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
local function unique(log,row)
 if not(type(row)=="table" and ordinal(row.id) and ordinal(row.year))then return end
 local seen
 for _,x in ipairs(log)do
  if type(x)~="table"then return end
  if x.id==row.id or row.ref and x.ref==row.ref then
   if x~=row or seen then return end;seen=true
  end
 end
 return seen
end
local function one(log,p)
 local found
 for _,x in ipairs(log)do if p(x)then if found then return end;found=x end end
 return found
end
local function founding(w,line,e)
 local q=one(w.chronicle.entries,function(x)return x.source=="civilization" and x.kind=="founding" and x.society_id==line.society_id end)
 if not(q and unique(w.chronicle.entries,q) and q.year<e.year and q.id<e.id)then return end
 local a=Birthplace.read(q);local t=Figures.founding_target(w,q.id)
 if a and a.species_id==line.species_id and a.region_id==e.region_id and t and t.line_id==line.id
     and t.founder and t.family==line.name and line.founding and line.settlement_id==line.founding.settlement_id then return q,t.founder end
end
local function line_for(w,k)
 return one(Figures.lines(w),function(l)return l.id==k.house and l.society_id==k.society and l.settlement_id==k.town end)
end
local function witness(w,e,r,craft)
 local entries=w.chronicle.entries
 if e.kind=="strategic_finished" and e.data.family=="workshop_practical" then
  local q=craft or require("scripts.chronicle_founders_work").read(w,e,r)
  if q and q.entry==e and q.opening==r.technology_opening and q.paid and q.opening and q.opening.detail=="Металлургия" then
   return {type="workshop",work=q.paid,source=r.prepared_by,opening=q.opening}
  end
 elseif e.kind=="strategic_finished" and e.data.family=="partnership" then
  local c=require("scripts.chronicle_house_continuity").read(w,e,r)
  if not (c and c.shipment and c.shipment==r.paid_entry)then return end
  local first=one(entries,function(x)return x.kind=="strategic_work" and x.data and x.data.id==e.data.id and x.data.completed==1 end)
  if first and first.year<c.shipment.year and unique(entries,first)then return {type="handoff",work=c.shipment,first=first}end
 elseif e.kind=="passage_traded" or e.kind=="passage_trained" then
  local legacy=require("scripts.chronicle_house_legacy").read(w,e,r)
  if not(legacy and r.body==legacy and r.contract and r.legacy_consequence)then return end
  local source=Pact.project_pair(r.contract,entries);local q=source and Projects.read(source,entries)
  if q and q.paid_entry then return {type="pact",work=q.paid_entry,source=source,signed=r.contract,result=r.legacy_consequence}end
 end
end
function M.read(w,e,r,craft)
 if not(type(w)=="table" and w.meta and ordinal(w.meta.year) and w.chronicle and type(w.chronicle.entries)=="table" and r
   and type(e)=="table" and type(e.data)=="table" and ordinal(e.year) and e.year<=w.meta.year
   and ((e.kind=="strategic_finished" and (e.data.family=="workshop_practical" or e.data.family=="partnership"))
       or e.kind=="passage_traded" or e.kind=="passage_trained"))then return end
 local log=w.chronicle.entries;if not unique(log,e)then return end
 local s=witness(w,e,r,craft);local paid=s and s.work;local a=paid and Deed.evidence(paid)
 if not (a and unique(log,paid) and paid.id<e.id and paid.year<=e.year and paid.region_id==e.region_id and a.society==e.society_id)then return end
 local l=line_for(w,a);if not(l and l.people and type(l.name)=="string" and #l.name>0 and (not l.untraced or l.untraced>e.year))then return end
 local f,founder=founding(w,l,e);if not(f and f.id<paid.id and f.year<paid.year)then return end
 local known,parent=Kin.links(l,w.meta.year)
 local person,index
 for i in ipairs(l.people)do local x=known(i)
  if x and x.id==a.person and x.name==a.name then if person then return end;person,index=x,i end
 end
 if not(person and person.adult_year and person.adult_year<=paid.year and require("scripts.figure_observation_end").paid_by(person,paid.year) and (not person.death_year or person.death_year>=paid.year))then return end
 local chain,visited={},{}
 while index do
  local p=known(index)
  if not p or visited[index] or p.first_seen>paid.year or type(p.name)~="string" or p.name==""then return end
  visited[index]=true;table.insert(chain,1,p);index=parent(index)
 end
 if #chain<3 or chain[1]~=l.people[1] or chain[1].name~=founder or chain[1].first_seen~=f.year then return end
 local display={}
 for i,p in ipairs(chain)do if i<2 or i>#chain-3 then display[#display+1]=p.name elseif display[#display]~="…" then display[#display+1]="…" end end
 local three={f};local function add(q)if q and unique(log,q)then three[#three+1]=q;return true end end
 local site=Birthplace.place(f);if not site then return end
 local lead=("Среди первых жителей посёлка %s был %s. "):format(site,founder)
 local gap=#chain==3 and "Два поколения спустя" or "Спустя несколько поколений"
 local dates={f.year}
 local note
 if s.type=="handoff"then
  local prev=Deed.evidence(s.first)
  if not(prev and prev.house==l.id and s.first.year>f.year and prev.person==chain[#chain-1].id
     and s.first.year<e.year and add(s.first) and add(paid))then return end
  local cargo=paid.data.measure.route
  local received=cargo.to_region==e.region_id
  local msg=received and (cargo.goods=="food" and "посёлок получил пищу" or "посёлок получил материалы")
      or (cargo.goods=="food" and "посёлок отправил пищу соседям" or "посёлок отправил материалы соседям")
  lead=("У начала этой ветви — %s, один из первых жителей посёлка %s. "):format(founder,site)
  note=("Первую поставку вёл %s. Ко второй дело перешло к следующему поколению того же рода. За груз отвечал уже %s: %s."):format(prev.name,person.name,msg)
  dates[2],dates[3]=s.first.year,e.year
 else
  if not(s.source and add(paid) and add(s.source) and s.source.year<e.year)then return end
  local death=person.status=="dead" and person.death_year
  if not (ordinal(death) and paid.year<death and death<e.year)then return end
  dates[2],dates[3],dates[4]=paid.year,death,e.year
  if s.type=="workshop"then
   if not add(s.opening)then return end
   note=("%s за оснастку мастерской отвечал %s. Мастерскую переоснастили, но работать с металлом здесь ещё не умели. %s не застал перемены: металлургия далась общине позже, после отдельной практической работы."):format(gap,person.name,person.name)
  else
   lead=("%s — один из первых жителей посёлка %s. "):format(founder,site)
   if not(add(s.signed) and s.signed.year<=e.year)then return end
   local first=s.source and s.source.data.measure.last.route
   if not(first and (first.goods=="food" or first.goods=="materials"))then return end
   local cargo=first.goods=="food" and "пищу" or "материалы"
   local freight=first.to_region==e.region_id and (first.goods=="food" and "от соседей пришла пища" or "от соседей пришли материалы") or ("соседям отправили "..cargo)
   note=("%s за обмен отвечал %s: %s. И после его смерти этот обмен дал плоды: по договору %s."):format(gap,person.name,freight,s.result)
  end
 end
 add(e)
 local years={};local count=0;for _,q in ipairs(three)do if not years[q.year]then count=count+1;years[q.year]=true end end
 if count<3 then return end
 return {line_id=l.id,line=l.name,chain=chain,thread=table.concat(display," → "),text=lead..note,dates=table.concat(dates," · "),span=f.year.."–"..e.year.." гг.",role=s.type,events=three,year=e.year}
end
-- View-scoped only: changing chapters, world slots or archive tabs ends the reading.
local function same_page(s,q)
 return q and s.view=="history" and not(s.figure_line or s.story_open or s.creator_modal or s.projects_sheet or s.legacy_modal or s.history_paid_origin or s.story_wait)
  and q.slot==s.world_index and q.w==s.world and s.history_event==q.e.id
end
function M.clear(s)
 s.house_arc_read,s.house_arc_offer=nil,nil
end
function M.reconcile(s)
 s.house_arc_offer=nil
 if not same_page(s,s.house_arc_read) then s.house_arc_read=nil end
end
function M.window_event(s,event)
 if event==window.WINDOW_EVENT_FOCUS_LOST and (s.deep_chapter or s.deep_offer) then require("scripts.chronicle_reading_state").clear(s);s.scene_dirty=true end
 if event==window.WINDOW_EVENT_FOCUS_LOST and (s.house_arc_read or s.house_arc_offer) then
  M.clear(s);s.scene_dirty=true
 end
end
function M.active(s,e)
 return same_page(s,s.house_arc_read) and s.house_arc_read.e==e
end
function M.toggle(s)
 local q=s.house_arc_offer
 if not same_page(s,q) or require("scripts.chronicle_view").links(s.world,q.e.id)~=q.e then return false end
 if M.active(s,q.e)then s.house_arc_read=nil else s.house_arc_read=q end
 s.scene_dirty=true
 return true
end
return M
