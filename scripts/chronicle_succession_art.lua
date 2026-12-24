-- Two records of origin separated by a recorded collapse. The new society
-- inherited knowledge, not the former person's body, job or personal memories.
local Inherit=require "scripts.chronicle_inheritance"
local Origin=require "scripts.society_origin"
local Figures=require "scripts.figures_reader"
local Art=require "scripts.chronicle_art"
local Portrait=require "hybrid.figure_portrait"
local M={}
local labels={ocean="ОКЕАН",tundra="ТУНДРА",boreal_forest="ХВОЙНЫЙ ЛЕС",
 temperate_forest="УМЕРЕННЫЙ ЛЕС",rainforest="ВЛАЖНЫЙ ЛЕС",grassland="СТЕПЬ",
 savanna="САВАННА",desert="ПУСТЫНЯ",wetland="БОЛОТА",alpine="ВЫСОКОГОРЬЕ"}
local function founding(w,row)
 local p=Origin.read(row)
 if not p or not labels[p.biome] then return end
 local r=w.planet.map.regions[p.region_id]
 if not r or r.id~=p.region_id then return end
 local l,who=Figures.founding_portrait(w,row.id)
 if l and who and l.society_id==p.society_id and l.species_id==p.species_id
    and l.origin_year==p.year and who.first_seen==p.year then
  return {place=p,entry=row,line=l,person=who}
 end
 return {place=p,entry=row}
end
function M.pick(w,e)
 if not e or e.kind~="revival" then return end
 local story=Inherit.read(w,e)
 if not story then return end
 local old,new=founding(w,story.old),founding(w,story.new)
 if not old or not new or not (old.person or new.person) then return end
 if old.person and new.person and old.person.id==new.person.id then return end
 return {old=old,new=new,collapse=story.link.year,entry=e}
end
local function landscape(s,p,x,y,w,h,ui)
 return Art.draw(s,{source="archived_civic_biome",region_id=p.place.region_id},
    p.place.biome,x,y,w,h,nil,ui)
end
local function founder(s,side,x,y,w,h,ui)
 if not side.person then return false end
 -- Separate study ground: it is not a reenactment or a portrait at collapse.
 Art.draw(s,{source="archived_civic_biome",region_id=0},"study",x,y+11,w,h-22,nil,ui)
 local n=(ui.portrait or Portrait.draw)(side.line,side.person,x,y+11,h-24,nil,{w=w-15,h=h-24},side.place.year)
 if not n then return false end
 s.nodes[#s.nodes+1]=n
 ui.box(s,x,y-h*.5+12,w,24,ui.colors.panel_alt)
 ui.text(s,x,y-h*.5+17,side.person.name.." · "..side.place.year,.47,ui.colors.text)
 ui.text(s,x,y-h*.5+5,"ПЕРВЫЙ ЧЛЕН РОДА · РЕКОНСТР.",.34,ui.colors.muted)
 return true
end
function M.draw(s,e,x,y,w,h,ui)
 local d=M.pick(s.world,e);if not d then return false end
 local c=ui.colors
 local compact=h<180
 local top=y+h*.5
 local cell=(w-10)*.5
 local header=compact and 16 or 22
 local plate=compact and h-57 or 90
 local labelh=compact and 29 or 32
 ui.box(s,x,y,w,h,c.panel_alt)
 ui.text(s,x,top-header*.5,compact and (d.old.place.region_id==d.new.place.region_id and "ОДНО МЕСТО · ДВА ОСНОВАНИЯ"
    or "НАСЛЕДИЕ · ДВА ОСНОВАНИЯ") or "СРЕДА ДВУХ ОСНОВАНИЙ · ИЛЛЮСТРАЦИЯ",compact and .38 or .49,c.accent)
 for i,p in ipairs({d.old,d.new})do
  local cx=x+(i==1 and -1 or 1)*(cell+4)*.5
  if not landscape(s,p,cx,top-header-plate*.5,cell,plate,ui) then return false end
  -- Subtle heading on the plate and dates below. Biome is the retained
  -- founding field, not today's environment or a georeferenced photograph.
  ui.box(s,cx,top-header-8,cell,16,c.panel)
  ui.text(s,cx,top-header-8,i==1 and "ПРЕЖНЯЯ" or "НОВАЯ",compact and .36 or .45,c.text)
  local by=top-header-plate
  ui.box(s,cx,by-labelh*.5,cell,labelh,c.panel)
  ui.text(s,cx,by-8,compact and ("ГОД "..p.place.year.." · РЕГ. "..p.place.region_id) or ("ОСНОВАНИЕ · "..p.place.year),compact and .35 or .46,c.text)
  ui.text(s,cx,by-20,compact and labels[p.place.biome] or ("РЕГИОН "..p.place.region_id.." · "..labels[p.place.biome]),compact and .34 or .40,c.muted)
 end
 if compact then
  ui.text(s,x,y-h*.5+6,"РАСПАД "..d.collapse.." · ИЛЛЮСТРАЦИЯ",.37,c.muted)
  return true
 end
 local seam=top-header-plate-labelh
 ui.text(s,x,seam-9,"РАСПАД · "..d.collapse.."  ·  ЧАСТЬ ЗНАНИЙ УНАСЛЕДОВАНА",.42,c.accent)
 local rowh=seam-(y-h*.5)-20
 local cy=y-h*.5+rowh*.5
 for i,p in ipairs({d.old,d.new})do
  local cx=x+(i==1 and -1 or 1)*(cell+4)*.5
  if not founder(s,p,cx,cy,cell,rowh,ui) then
   ui.box(s,cx,cy,cell,rowh,c.panel)
   ui.text(s,cx,cy+21,i==1 and "ПРЕЖНЕЕ ОБЩЕСТВО" or "НОВОЕ ОБЩЕСТВО",.45,c.accent)
   ui.text(s,cx,cy+3,"ЖИТЕЛЕЙ: "..p.place.headcount,.54,c.text)
   ui.text(s,cx,cy-15,"ПОРТРЕТ НЕ ПОДТВЕРЖДЁН",.39,c.muted)
   ui.text(s,cx,cy-31,"ГОД "..p.place.year,.38,c.muted)
  end
 end
 return true
end
return M
