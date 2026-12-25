-- Two scenes from earlier dated settlement records. The mechanical era is
-- society-wide; do not attach it or the urbanism opening to either region.
local M={}
local Deep=require "scripts.chronicle_deep_reader"
local R=require "scripts.situation_rule_catalog"
local O=require "scripts.society_origin"
local Art=require "scripts.chronicle_art"
local names={grassland="Степь",savanna="Саванна",rainforest="Влажный лес",temperate_forest="Умеренный лес",
 boreal_forest="Хвойный лес",alpine="Высокогорье",desert="Пустыня",wetland="Болота",tundra="Тундра",ocean="Океан"}
local function native(w,e)
 local m
 for _,r in ipairs(w.civilization.events)do
  if r.kind==e.kind and r.year==e.year and r.civilization_id==e.society_id and r.region_id==e.region_id then
   if m then return end
   m=r
  end
 end
 if not(m and m.domain=="civilization" and m.ref==e.ref)then return end
 if e.kind=="founding" then
  return m.society_origin and m.detail==m.society_origin.species_id and m
 end
 return m.detail==e.detail and m
end
function M.read(w,e,plate)
 if not(e and e.source=="civilization" and e.kind=="era_transition" and e.region_id==0 and plate
   and plate.from=="Локальные практики" and plate.to=="Механические сети"
   and e.detail==plate.from.." → "..plate.to and plate.year==e.year)then return end
 local story=Deep.read(w,e)
 if not(story and #story.ids==4 and story.ids[4]==e.id)then return end
 -- Recover only the three vetted endpoints. Do not rebuild whole map
 -- indices for each date when the Android reader opens this panel.
 local f,x,t
 for _,row in ipairs(w.chronicle.entries)do
  if row.id==story.ids[1] then f=row elseif row.id==story.ids[2] then x=row
  elseif row.id==story.ids[3] then t=row end
  if f and x and t then break end
 end
 if not(f and f.kind=="founding" and x and x.kind=="settlement" and t and t.kind=="technology"
  and t.region_id==0 and t.detail=="Городское хозяйство" and native(w,t)
  and f.society_id==e.society_id and x.society_id==e.society_id and t.society_id==e.society_id
  and f.year<x.year and x.year<t.year and t.year<e.year and f.region_id~=x.region_id)then return end
 local o,raw=O.read(f),native(w,f)
 local found=raw and O.read(raw)
 if not(o and found and o.biome==found.biome and o.headcount==found.headcount and o.species_id==found.species_id
  and names[o.biome])then return end
 local recorded=R.observation(x);local raw_x=native(w,x);local actual=raw_x and R.autonomous("civilization",raw_x)
 if not(recorded and recorded.rule_id=="settlement_expansion" and actual and actual.rule_id==recorded.rule_id
  and recorded.actors[2].id==actual.actors[2].id and actual.actors[2].region_id==x.region_id
  and recorded.actors[1].id==actual.actors[1].id and recorded.actors[1].region_id==actual.actors[1].region_id
  and recorded.site.biome==actual.site.biome and names[actual.site.biome]
  and recorded.after.founded.population==actual.after.founded.population)then return end
 return {f=f,x=x,t=t,o=o,exp=actual,plate=plate}
end
function M.draw(s,e,plate,x,y,w,h,ui)
 -- Compact cards retain the original simple era change. Only draw the
 -- illustrated episode where both archival captions fit at phone scale.
 if not(s and type(s.nodes)=="table" and w>=350 and h>=275)then return false end
 local m=M.read(s.world,e,plate);if not m then return false end
 local c=ui.colors;local top,bottom=y+h*.5,y-h*.5;local pw=(w-14)*.5
 local ph=h-120;local py=top-29-ph*.5
 ui.box(s,x,y,w,h,c.panel_alt)
 ui.text(s,x,top-12,"ПОСЕЛЕНИЯ ДО СМЕНЫ ЭПОХИ",.52,c.accent)
 local terrain={box=ui.box,text=ui.text,colors=c,panorama=true}
 for i,v in ipairs{{m.f,m.o.biome,m.o.headcount},{m.x,m.exp.site.biome,m.exp.after.founded.population}}do
  local p,biome,count=v[1],v[2],v[3]
  local cx=x+(i==1 and -1 or 1)*(pw+4)*.5
  -- Archival site and environment only. No present climate, buildings or
  -- residents are projected backwards, even if the settlement still lives.
  Art.draw(s,{source="archived_settlement_site",region_id=p.region_id},biome,cx,py,pw,ph,nil,terrain)
  ui.box(s,cx,py+ph*.5-10,pw,20,c.panel)
  ui.text(s,cx,py+ph*.5-10,("%d г. · Регион %d"):format(p.year,p.region_id),.45,c.text)
  ui.box(s,cx,py-ph*.5+17,pw,34,c.panel)
  ui.text(s,cx,py-ph*.5+24,names[biome],.49,c.text)
  ui.text(s,cx,py-ph*.5+9,("%s: %d"):format(i==1 and "При основании" or "Переселились",count),.39,c.muted)
 end
 ui.text(s,x,bottom+78,"СРЕДА ПО АРХИВНЫМ ЗАПИСЯМ · ИЛЛЮСТРАЦИЯ",.34,c.muted)
 ui.box(s,x,bottom+65,w-22,1,c.border)
 ui.text(s,x,bottom+51,("Технология · %d г. · %s"):format(m.t.year,m.t.detail),.51,c.text)
 ui.text(s,x,bottom+30,("Эпоха · %d г. · %s"):format(e.year,plate.to),.59,c.selected)
 ui.text(s,x,bottom+10,"СМЕНА ЭПОХИ ВСЕГО ОБЩЕСТВА",.37,c.accent)
 return true
end
return M
