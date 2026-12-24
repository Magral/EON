-- Match the subject and time of the illustrated detail, not today's ecology.
local Civic=require "scripts.chronicle_civic_scenes"
local Origin=require "scripts.society_origin"
local Inherit=require "scripts.chronicle_inheritance"
local Art=require "scripts.chronicle_art"
local M={}
local labels={ocean="ОКЕАН",tundra="ТУНДРА",boreal_forest="ХВОЙНЫЙ ЛЕС",
 temperate_forest="УМЕРЕННЫЙ ЛЕС",rainforest="ВЛАЖНЫЙ ЛЕС",grassland="СТЕПЬ",
 savanna="САВАННА",desert="ПУСТЫНЯ",wetland="БОЛОТА",alpine="ВЫСОКОГОРЬЕ"}
local function founding(w,row,e)
 local snap=row and Origin.read(row)
 if not snap or row.society_id~=e.society_id or row.year>e.year or row.id>=e.id or not labels[snap.biome] then return end
 local r=w.planet and w.planet.map and w.planet.map.regions[snap.region_id]
 if not r or r.id~=snap.region_id then return end
 return {id=snap.region_id,biome=snap.biome,year=snap.year,species=snap.species_id,source_id=row.id}
end
function M.pick(w,e)
 local page=Civic.read(w,e)
 if not page or page.keep_original then return end
 if e.kind=="revival" then
  local h=Inherit.read(w,e);local p=h and founding(w,h.new,e)
  if p and p.id==e.region_id and p.year==e.year then
   return {role="event",place=p,subject=e.society_id,event_id=e.id,
    caption="НОВЫЙ ПОСЁЛОК · СРЕДА ПРИ ОСНОВАНИИ",
    note="ИСТОКИ ПРЕЖНЕЙ ОБЩИНЫ · РЕГИОН "..h.old.region_id}
  end
  return
 end
 local found,practice,parallel
 for _,ref in ipairs(page.refs)do
  local n=ref:match("^context:founding:(%d+)$");if n then if found then return end;found=tonumber(n) end
  practice=practice or ref:match("^context:practice:%d+$")
  parallel=parallel or ref:match("^context:discovery:%d+$")
 end
 if not found or parallel or not (e.kind=="government" or (e.kind=="scientific_discovery" and practice)) then return end
 local row;for _,r in ipairs(w.chronicle.entries)do if r.id==found then if row then return end;row=r end end
 local p=founding(w,row,e);if not p then return end
 return {role="origin",place=p,subject=e.society_id,event_id=e.id,caption="ИСТОКИ ОБЩИНЫ",
  note=e.kind=="government" and "МЕСТО СМЕНЫ ВЛАСТИ НЕ ЗАПИСАНО" or "МЕСТО ОТКРЫТИЯ НЕ ЗАПИСАНО"}
end
function M.draw(self,e,x,y,w,h,ui)
 local s=M.pick(self.world,e);if not s then return false end
 local p=s.place
 if not Art.draw(self,{source="archived_civic_biome",region_id=p.id},p.biome,x,y,w,h,nil,ui) then return false end
 ui.box(self,x,y-h*.5+22,w,44,ui.colors.panel)
 ui.text(self,x,y-h*.5+34,s.caption.." · "..p.year,.43,ui.colors.text)
 ui.text(self,x,y-h*.5+21,"РЕГИОН "..p.id.." · "..labels[p.biome],.39,ui.colors.text)
 ui.text(self,x,y-h*.5+8,s.note,.35,ui.colors.muted)
 return true
end
return M
