-- Match the subject and time of the illustrated detail, not today's ecology.
local Civic=require "scripts.chronicle_civic_scenes"
local Origin=require "scripts.society_origin"
local Inherit=require "scripts.chronicle_inheritance"
local Art=require "scripts.chronicle_art"
local Govt=require "scripts.chronicle_government"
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
 if not page or (page.keep_original and e.kind~="government") then return end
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
 local transition=e.kind=="government" and page.keep_original and Govt.past(w,e) or nil
 if e.kind=="government" and page.keep_original and not transition then return end
 return {role="origin",place=p,subject=e.society_id,event_id=e.id,caption="ИСТОКИ ОБЩИНЫ",transition=transition,
  note=e.kind=="government" and "МЕСТО СМЕНЫ ВЛАСТИ НЕ ЗАПИСАНО" or "МЕСТО ОТКРЫТИЯ НЕ ЗАПИСАНО"}
end
-- Editorial emblems describe only the verified political forms, never an
-- archaeological seal or a historical scene. They are shared by all species.
local forms={
 ["Совет старейшин"]={1,"СОВЕТ","СТАРЕЙШИН"},
 ["Город-государство"]={2,"ГОРОД-ГОСУДАРСТВО"},
 ["Городская республика"]={3,"ГОРОДСКАЯ","РЕСПУБЛИКА"},
 ["Наследственная монархия"]={4,"НАСЛЕДСТВЕННАЯ","МОНАРХИЯ"}
}
local function draw_transition(self,s,year,x,y,w,h,ui)
 local a,b=forms[s.was],forms[s.now]
 if not a or not b then return end
 ui.box(self,x,y,w,h,ui.colors.panel_alt)
 ui.text(self,x,y+h*.5-10,"СМЕНА УСТРОЯ · УСЛОВНЫЕ ЗНАКИ",.39,ui.colors.muted)
 local side_w=(w-39)*.5
 for i,form in ipairs({a,b})do
  local sign=i==1 and -1 or 1
  local cx=x+sign*(w*.25+4)
  local node=ui.box(self,cx,y+3,side_w,52,vmath.vector4(1,1,1,1))
  gui.set_material(node,"chronicle_plate")
  gui.set(node,"plate_view",vmath.vector4(form[1],0,side_w/52,7))
  gui.set(node,"plate_land",i==1 and vmath.vector4(.29,.72,.74,1) or vmath.vector4(.97,.71,.37,1))
  -- The prior transition introduced the 'from' form; this is not a
  -- conjectured duration or an invented date of a ruler's accession.
  ui.text(self,cx,y+31,"С "..tostring(i==1 and s.prior.year or year),.42,ui.colors.text)
  ui.text(self,cx,y-(form[3] and 32 or 38),form[2],.42,ui.colors.text)
  if form[3] then ui.text(self,cx,y-44,form[3],.42,ui.colors.text) end
 end
 ui.text(self,x,y+5,"→",.65,ui.colors.muted)
end
function M.draw(self,e,x,y,w,h,ui)
 if e.kind=="scientific_discovery" and require("scripts.chronicle_engineering_art").draw(self,e,x,y,w,h,ui) then return true end
 local s=M.pick(self.world,e);if not s then return false end
 -- For a verified revival, show both dated founding records and only
 -- an attested first member. The chapter's prose and inheritance links stay.
 if e.kind=="revival" and require("scripts.chronicle_succession_art").draw(self,e,x,y,w,h,ui) then return true end
 local p=s.place
 local band=s.transition and forms[s.transition.was] and forms[s.transition.now] and 108 or 0
 local py,ph=y+band*.5,h-band
 if not Art.draw(self,{source="archived_civic_biome",region_id=p.id},p.biome,x,py,w,ph,nil,ui) then return false end
 ui.box(self,x,py-ph*.5+22,w,44,ui.colors.panel)
 ui.text(self,x,py-ph*.5+34,s.caption.." · "..p.year,.43,ui.colors.text)
 ui.text(self,x,py-ph*.5+21,"РЕГИОН "..p.id.." · "..labels[p.biome]..(band>0 and " · ИЛЛЮСТРАЦИЯ" or ""),.39,ui.colors.text)
 ui.text(self,x,py-ph*.5+8,s.note,.35,ui.colors.muted)
 if band>0 then
  draw_transition(self,s.transition,e.year,x,y-h*.5+band*.5,w,band,ui)
 end
 return true
end
return M
