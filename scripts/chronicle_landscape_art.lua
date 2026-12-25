-- Two actual records for the same region. The painter's views are not
-- historical photographs, do not assert cause, and add no residents or
-- buildings at the later date. A portrait belongs only to the earlier record.
local Memory=require "scripts.chronicle_landscape_memory"
local Biomes=require "scripts.chronicle_biome_record"
local Rules=require "scripts.situation_rule_catalog"
local Figures=require "scripts.figures_reader"
local Colony=require "scripts.colony_house_reader"
local Identity=require "scripts.colony_house_identity"
local Portrait=require "hybrid.figure_portrait"
local Art=require "scripts.chronicle_art"
local M={}
local labels={grassland="ЛУГА",temperate_forest="УМЕРЕННЫЙ ЛЕС",boreal_forest="ХВОЙНЫЙ ЛЕС",rainforest="ВЛАЖНЫЙ ЛЕС",desert="ПУСТЫНЯ"}
local function one(rows,p)
 if type(rows)~="table"then return end
 local out
 for _,q in ipairs(rows)do if type(q)=="table" and p(q)then if out then return end;out=q end end
 return out
end
local function anchor_portrait(w,a,receipt)
 if a.kind=="founding"then
  local line,p,body=Figures.founding_portrait(w,a.id)
  if line and p and body=="grazer_upright" and p.first_seen==a.year and p.adult_year==a.year then
   return {line=line,person=p,body=body}
  end
 elseif receipt and type(receipt.actors)=="table"then
  local src,dst=receipt.actors[1],receipt.actors[2]
  if not(src and dst and dst.region_id==a.region_id and receipt.society_id==a.society_id)then return end
  local line=one(Colony.lines(w),function(l)return l.settlement_id==dst.id end)
  local local_site=line and Identity.site(w,line)
  local first=line and line.people and line.people[1]
  if not(local_site and first and local_site.year==a.year and local_site.region_id==dst.region_id
    and local_site.source_region_id==src.region_id and local_site.source_settlement==src.id and line.society_id==a.society_id
    and first.first_seen==a.year and first.adult_year==a.year)then return end
  local root=one(Figures.lines(w),function(l)return l.society_id==line.society_id and l.founding~=nil end)
  local art=root and Portrait.colony_likeness(w,root,line,first,1)
  if art and art.body=="grazer_upright" and art.file==art.body and not art.plan then
   return {line=root,local_line=line,person=first,body=art.body}
  end
 end
end
function M.read(w,e)
 local q=Memory.read(w,e);if not q then return end
 local from,to=Biomes.biomes(e)
 if not(from=="grassland" and labels[to])then return end
 local log=w.planet and w.planet.climate and w.planet.climate.biome_change_log
 local raw=one(log,function(r)return r.year==e.year and r.region_id==e.region_id end)
 if not(raw and raw.from==from and raw.to==to)then return end
 local a=q.anchor
 local receipt=a.kind=="settlement" and Rules.observation(a)
 local population=receipt and receipt.after and receipt.after.founded and receipt.after.founded.population
 if a.kind=="settlement" and not(type(population)=="number" and population>=1 and population%1==0 and population<math.huge)then return end
 return {entry=e,before=a,from=from,to=to,raw=raw,population=population,portrait=anchor_portrait(w,a,receipt)}
end
local function plate(s,p,biome,x,y,w,h,ui)
 return Art.draw(s,{source="archived_civic_biome",region_id=p.entry.region_id},biome,x,y,w,h,nil,
  {box=ui.box,text=ui.text,colors=ui.colors,panorama=true})
end
local function portrait(s,p,x,y,w,h,ui)
 local d=p.portrait;local n
 if d.local_line then n=(ui.local_portrait or Portrait.draw_colony)(s.world,d.line,d.local_line,d.person,1,x,y,h,{w=w,h=h},nil)
 else n=(ui.origin_portrait or Portrait.draw)(d.line,d.person,x,y,h,nil,{w=w,h=h},p.before.year)end
 if not n then return false end
 s.nodes[#s.nodes+1]=n;return true
end
function M.draw(s,e,x,y,w,h,ui)
 if not(type(s)=="table" and type(s.nodes)=="table" and type(w)=="number" and type(h)=="number" and w<math.huge and h<math.huge)then return false end
 local small=h<180
 if not((small and w>=180 and h>=125) or (not small and w>=350 and h>=275))then return false end
 local p=M.read(s.world,e);if not p then return false end
 local c,top,floor=ui.colors,y+h*.5,y-h*.5;local start=#s.nodes
 local function rollback()
  for i=#s.nodes,start+1,-1 do gui.delete_node(s.nodes[i]);s.nodes[i]=nil end
  return false
 end
 ui.box(s,x,y,w,h,c.panel_alt)
 if small then
  ui.text(s,x,top-8,("РЕГИОН %d · ДВЕ ЗАПИСИ"):format(e.region_id),.36,c.accent)
  -- Preserve tall scenery on the narrow list. The earlier landscape is
  -- the smaller context pane; the later recorded environment is the hero.
  local hh=h-33;local cy=top-16-hh*.5
  local oldw=(w-11)*.38;local neww=w-11-oldw
  local ox=x-w*.5+4+oldw*.5;local nx=x+w*.5-4-neww*.5
  for i,t in ipairs{{p.from,p.before.year,ox,oldw},{p.to,e.year,nx,neww}}do
   if not plate(s,p,t[1],t[3],cy,t[4],hh,ui)then return rollback()end
   local label_y=cy-hh*.5+12
   ui.box(s,t[3],label_y,t[4],24,c.panel)
   ui.text(s,t[3],label_y+6,("%d Г."):format(t[2]),.40,i==1 and c.text or c.accent)
   ui.text(s,t[3],label_y-6,labels[t[1]],.34,i==1 and c.text or c.accent)
  end
  ui.text(s,x,floor+7,"СРЕДА · ИЛЛЮСТРАЦИЯ",.34,c.muted)
 else
  ui.text(s,x,top-9,("ИСТОРИЯ ОДНОГО РЕГИОНА · %d"):format(e.region_id),.51,c.accent)
  local ph=math.min(100,h*.31);local next_h=h-62-ph
  local t1=top-18;local y1=t1-ph*.5
  local shade=p.portrait and (w-8)*.26 or 0
  local lw=w-8-(shade>0 and shade+4 or 0)
  local lx=x-w*.5+4+lw*.5
  if not plate(s,p,p.from,lx,y1,lw,ph,ui)then return rollback()end
  if shade>0 then
   local rx=x+w*.5-4-shade*.5
   -- Separate archive inset, never a person placed into the later landscape.
   ui.box(s,rx,y1,shade,ph,c.panel)
   if not portrait(s,p,rx,y1+12,shade-6,ph-27,ui)then return rollback()end
   ui.text(s,rx,t1-ph+17,p.portrait.person.name,.46,c.text)
   ui.text(s,rx,t1-ph+6,"РОД · РЕК.",.34,c.muted)
  end
  ui.text(s,x,t1-ph-8,("%d Г. · ЛУГА · %s"):format(p.before.year,p.population and ("ПЕРЕСЕЛИЛИСЬ "..p.population) or "ОСНОВАНИЕ ОБЩЕСТВА"),.43,c.text)
  local y2=t1-ph-19-next_h*.5
  if not plate(s,p,p.to,x,y2,w-8,next_h,ui)then return rollback()end
  ui.text(s,x,y2-next_h*.5-8,("%d Г. · %s"):format(e.year,labels[p.to]),.50,c.accent)
  ui.text(s,x,floor+5,"ИЛЛЮСТРАЦИЯ ДВУХ ЗАПИСЕЙ · НЕ СНИМОК",.36,c.muted)
 end
 return true
end
return M
