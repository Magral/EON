-- Two first recorded residents of two distinct houses, not evidence that
-- either individual migrated, built a settlement, or met the other person.
local Rules=require "scripts.situation_rule_catalog"
local Origin=require "scripts.society_origin"
local Figures=require "scripts.figures_reader"
local Colony=require "scripts.colony_house_reader"
local Identity=require "scripts.colony_house_identity"
local Portrait=require "hybrid.figure_portrait"
local M={}
local function one(rows,p)
 if type(rows)~="table" then return end
 local out
 for _,v in ipairs(rows or {})do if type(v)=="table" and p(v) then if out then return end;out=v end end
 return out
end
local function int(n)return type(n)=="number" and n>=1 and n%1==0 and n<math.huge end
function M.read(w,e)
 if not(type(w)=="table" and type(w.meta)=="table" and type(w.chronicle)=="table" and int(w.meta.year) and type(e)=="table" and int(e.id) and int(e.year) and e.year<=w.meta.year
   and e.source=="civilization" and e.kind=="settlement" and e.detail=="expansion"
   and one(w.chronicle.entries,function(q)return q.id==e.id end)==e)then return end
 local q=Rules.observation(e)
 if not(type(q)=="table" and q.rule_id=="settlement_expansion" and q.society_id==e.society_id
   and type(q.site)=="table" and q.site.biome=="ocean" and type(q.actors)=="table")then return end
 local a,b=q.actors[1],q.actors[2]
 if not(type(a)=="table" and type(b)=="table" and type(a.id)=="string" and type(b.id)=="string"
   and int(a.region_id) and int(b.region_id))then return end
 local f=one(w.chronicle.entries,function(p)return p.source=="civilization" and p.kind=="founding" and p.society_id==e.society_id end)
 local o=f and Origin.read(f)
 if not(o and f.id<e.id and f.year<e.year and o.biome=="ocean" and o.subsistence=="aquatic" and o.region_id==a.region_id)then return end
 local line,person,body=Figures.founding_portrait(w,f.id)
 if not(line and person and (body=="filter_a_risen" or body=="filter_b_swimming")
   and line.settlement_id==a.id and line.society_id==e.society_id)then return end
 local original=Portrait.describe(line,person)
 if not(original and original.file==body and original.body==body and not original.plan)then return end
 local local_line=one(Colony.lines(w),function(l)return l.settlement_id==b.id end)
 local site=local_line and Identity.site(w,local_line)
 local first=local_line and type(local_line.people)=="table" and local_line.people[1]
 if not(site and first and site.year==e.year and site.region_id==b.region_id and site.source_region_id==a.region_id
   and site.source_settlement==a.id and local_line.society_id==e.society_id and local_line.species_id==o.species_id
   and first.id~=person.id and first.first_seen==e.year and first.adult_year==e.year)then return end
 local art=Portrait.colony_likeness(w,line,local_line,first,1)
 if not(art and art.file==body and art.body==body and not art.plan and person.portrait.k~=first.portrait.k)then return end
 return {event=e,first=f,proof=q,line=line,person=person,local_line=local_line,local_person=first,
     from=a.region_id,to=b.region_id,from_year=f.year,to_year=e.year,body=body}
end
-- Neutral water study, not a reconstruction of actual depth, landscape,
-- buildings or movement. Uses the existing procedural underwater material.
local function water(s,x,y,w,h,ui)
 local n=ui.box(s,x,y,w,h,vmath.vector4(1,1,1,1))
 gui.set_material(n,"story_ocean_floor")
 gui.set(n,"floor_parameters",vmath.vector4(2.4,0,w/h,.5))
 gui.set(n,"floor_shape",vmath.vector4(.20,.04,.65,.92))
 gui.set(n,"surface_optics",vmath.vector4(1,0,0,0))
end
local function paint(s,d,i,x,y,w,h,ui)
 local n
 if i==1 then n=(ui.origin_portrait or Portrait.draw)(d.line,d.person,x,y,h-4,nil,{w=w-8,h=h-4},d.from_year)
 else n=(ui.colony_portrait or Portrait.draw_colony)(s.world,d.line,d.local_line,d.local_person,1,x,y,h-4,{w=w-8,h=h-4},nil)end
 if not n then return false end
 s.nodes[#s.nodes+1]=n;return true
end
-- The detail footer needs 278px, otherwise it overlays the lower plate.
-- The list plate is a separate, deliberately compact composition.
function M.draw(s,x,y,w,h,o,u)
 if not(type(s)=="table" and type(s.nodes)=="table" and type(o)=="table"
   and type(w)=="number" and type(h)=="number" and w<math.huge and h<math.huge)then return false end
 local compact=h<180
 if not((compact and w>=180 and h>=120) or (not compact and w>=310 and h>=278))then return false end
 local e=o.expansion_entry
 local d=M.read(s.world,e);if not d then return false end
 local c,top,floor=u.colors,y+h*.5,y-h*.5
 local start=#s.nodes
 local function rollback()
  -- The renderer returns the owner node; deleting it also deletes children.
  -- Paint returns nil before allocating if a portrait recipe is rejected.
  -- Preserve every node belonging to earlier cards and the chapter UI.
  for i=#s.nodes,start+1,-1 do gui.delete_node(s.nodes[i]);s.nodes[i]=nil end
  return false
 end
 local from={d.person,d.from,d.from_year}
 local dest={d.local_person,d.to,d.to_year}
 local both={from,dest}
 u.box(s,x,y,w,h,c.panel_alt)
 if compact then
  local cell=(w-8)*.5
  local plate=h-77
  local yy=top-16-plate*.5
  u.text(s,x,top-8,"ДВА МЕСТНЫХ РОДА",.39,c.accent)
  for i,t in ipairs(both)do
   local cx=x+(i==1 and -1 or 1)*(cell+3)*.5
   water(s,cx,yy,cell,plate,u)
   if not paint(s,d,i,cx,yy,cell,plate,u)then return rollback() end
   u.text(s,cx,yy-plate*.5-8,t[1].name,.44,c.text)
   u.text(s,cx,yy-plate*.5-20,("Г. %d · РЕГ. %d"):format(t[3],t[2]),.36,c.muted)
  end
  u.text(s,x,floor+29,o.place,.35,c.text)
  u.text(s,x,floor+18,o.metric,.38,c.accent)
  u.text(s,x,floor+7,"ОБЛИК · НЕ СЦЕНА ПЕРЕСЕЛЕНИЯ",.34,c.muted)
 else
  u.text(s,x,top-10,"ПЕРВЫЕ ЗАПИСИ ДВУХ МЕСТНЫХ РОДОВ",.50,c.accent)
  local pic=w*.59
  for i,t in ipairs(both)do
   local yy=top-66-(i-1)*96
   local px=x-w*.20
   water(s,px,yy,pic,88,u)
   if not paint(s,d,i,px,yy,pic,88,u)then return rollback() end
   local rx=x+w*.30
   u.text(s,rx,yy+22,i==1 and "ИСХОДНЫЙ РОД" or "МЕСТНЫЙ РОД",.41,c.muted)
   u.text(s,rx,yy+7,t[1].name,.60,c.text)
   u.text(s,rx,yy-8,"«"..(i==1 and d.line.name or d.local_line.name).."»",.42,c.muted)
   u.text(s,rx,yy-27,("ГОД %d · РЕГИОН %d"):format(t[3],t[2]),.40,c.accent)
  end
  u.text(s,x,floor+61,"РЕКОНСТРУКЦИЯ ОБЛИКА · НЕ СЦЕНА ПЕРЕСЕЛЕНИЯ",.38,c.muted)
  u.text(s,x,floor+45,o.metric,.46,c.accent)
  u.text(s,x,floor+29,o.place,.46,c.text)
  u.text(s,x,floor+13,o.note,.42,c.muted)
 end
 return true
end
return M
