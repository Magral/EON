-- A dated earlier equipment reconstruction and an editorial close-up of
-- that same plate. Neither is a scene of discovery or a named inventor.
local Civic=require "scripts.chronicle_civic_scenes"
local Discovery=require "scripts.chronicle_discovery"
local Equipment=require "scripts.chronicle_equipment_art"
local Portrait=require "hybrid.figure_portrait"
local Art=require "scripts.chronicle_art"
local M={}
-- Source-native crop centres, not model anatomy. These are the established
-- flint axe and metal clamp layers documented in docs/art/figure_civic_plate.
local crops={
 citizen_grazer_upright_tools={body="grazer_upright",fx=510/620,fy=260/840,span=.34,vertical=.35,label="РАННЕЕ ОРУДИЕ"},
 citizen_filter_risen_metal={body="filter_a_risen",fx=817/896,fy=377/540,span=.24,vertical=.30,label="МЕТАЛЛИЧЕСКАЯ ОСНАСТКА"},
}
function M.pick(w,e)
 local d=Discovery.read(w,e)
 if not(d and d.field=="engineering")then return end
 local p=Civic.read(w,e)
 if not(p and type(p.refs)=="table")then return end
 local id
 for _,q in ipairs(p.refs)do
  local v=type(q)=="string" and q:match("^context:tools:(%d+)$")
  if v then if id then return end;id=tonumber(v) end
 end
 if not id then return end
 local old
 for _,r in ipairs(w.chronicle.entries)do if r.id==id then if old then return end;old=r end end
 if not(old and old.id<e.id and old.year<e.year and old.society_id==e.society_id)then return end
 local s=Equipment.pick(w,old)
 local recipe=s and crops[s.image]
 if not(recipe and s.look.year==old.year and s.look.source==old.id and s.look.material_source==old.id)then return end
 local actual=Portrait.describe(s.line,s.person)
 if not(actual and actual.body==recipe.body and actual.file==recipe.body and not actual.plan)then return end
 return {entry=e,before=old,source=s,recipe=recipe,flip=actual.flip,ratio=actual.ratio}
end
local function plate(self,p,x,y,w,h,ui)
 if p.recipe.body=="filter_a_risen" then
  -- A neutral underwater study, not a reconstruction of any actual depth.
  local n=ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1))
  gui.set_material(n,"story_ocean_floor")
  gui.set(n,"floor_parameters",vmath.vector4(2.4,0,w/h,.5))
  gui.set(n,"floor_shape",vmath.vector4(.20,.04,.65,.92))
  gui.set(n,"surface_optics",vmath.vector4(1,0,0,0))
  return true
 end
 return Art.draw(self,{source="archived_equipment",region_id=0},"study",x,y,w,h,nil,ui)
end
local function full(self,p,x,y,w,h,ui)
 local s=p.source
 local n=(ui.equipment_portrait or Portrait.draw)(s.line,s.person,x,y,h,s.look,{w=w,h=h,citizen=true},p.before.year)
 if not n then return false end
 self.nodes[#self.nodes+1]=n;return true
end
local function detail(self,p,x,y,w,h,ui)
 -- Same actual portrait recipe, clipped to one documented equipment grip.
 -- No image files are duplicated and no new gesture is generated.
 local s,r=p.source,p.recipe
 local clip=gui.new_box_node(vmath.vector3(x,y,0),vmath.vector3(w,h,0))
 gui.set_clipping_mode(clip,gui.CLIPPING_MODE_STENCIL);gui.set_clipping_visible(clip,false)
 self.nodes[#self.nodes+1]=clip
 local span=math.min(w/r.span,h/r.vertical*p.ratio)
 local n,f=(ui.equipment_portrait or Portrait.draw)(s.line,s.person,x,y,span*2,s.look,{w=span,h=span*2,citizen=true},p.before.year)
 if not n then return false end
 if not f or f.flip~=p.flip then gui.delete_node(n);return false end
 local size=gui.get_size(n)
 local pos=vmath.vector3(x-(r.fx-.5)*size.x*f.flip,y+(r.fy-.5)*size.y,0)
 gui.set_position(n,pos)
 -- The existing paint material samples screen coordinates. Rebase the
 -- actual fitted plate before parenting it to the stencil: otherwise the
 -- zoom could shift the individual's pigmentation and grip shading.
 local a=gui.get_screen_position(n)
 gui.set_position(n,vmath.vector3(pos.x+size.x,pos.y+size.y,0))
 local b=gui.get_screen_position(n)
 gui.set_position(n,pos)
 gui.set(n,"figure_frame",vmath.vector4(a.x,a.y,math.max(1,b.x-a.x),math.max(1,b.y-a.y)))
 gui.set_parent(n,clip,true)
 return true
end
function M.draw(self,e,x,y,w,h,ui)
 if not(type(self)=="table" and type(self.nodes)=="table" and type(w)=="number" and type(h)=="number"
  and w<math.huge and h<math.huge)then return false end
 local small=h<180
 if not((small and w>=180 and h>=125) or (not small and w>=350 and h>=275))then return false end
 local p=M.pick(self.world,e);if not p then return false end
 local c,top,bottom=ui.colors,y+h*.5,y-h*.5
 local start=#self.nodes
 local function rollback()
  for i=#self.nodes,start+1,-1 do gui.delete_node(self.nodes[i]);self.nodes[i]=nil end
  return false
 end
 ui.box(self,x,y,w,h,c.panel_alt)
 ui.text(self,x,top-10,("ДО ОТКРЫТИЯ · %d Г."):format(p.before.year),small and .40 or .52,c.accent)
 if small then
  local hh=h-63;local yy=top-20-hh*.5
  local pw=(w-12)*.43;local mw=w-12-pw
  local px=x-w*.5+4+pw*.5;local mx=x+w*.5-4-mw*.5
  if not(plate(self,p,px,yy,pw,hh,ui) and full(self,p,px,yy,pw-4,hh-4,ui))then return rollback()end
  if not(plate(self,p,mx,yy,mw,hh,ui) and detail(self,p,mx,yy,mw-4,hh-4,ui))then return rollback()end
  ui.text(self,x,bottom+33,p.before.detail,.42,c.text)
  ui.text(self,x,bottom+21,"ОСНАСТКА · РЕКОНСТРУКЦИЯ",.34,c.muted)
  ui.text(self,x,bottom+8,"ОТКРЫТИЕ · "..e.year.." Г.",.39,c.accent)
 else
  local panel_h=h-88;local yy=top-24-panel_h*.5
  local pw=(w-19)*.55;local mw=w-19-pw
  local px=x-w*.5+6+pw*.5;local mx=x+w*.5-6-mw*.5
  if not(plate(self,p,px,yy,pw,panel_h,ui) and full(self,p,px,yy+9,pw-8,panel_h-24,ui))then return rollback()end
  local zh=panel_h-18;local zy=yy+9
  if not(plate(self,p,mx,zy,mw,zh,ui) and detail(self,p,mx,zy,mw-4,zh-4,ui))then return rollback()end
  ui.text(self,mx,yy-panel_h*.5+8,"ДЕТАЛЬ ОСНАСТКИ · РЕК.",.34,c.muted)
  ui.text(self,px,yy-panel_h*.5+8,"ОБЛИК · РЕКОНСТРУКЦИЯ",.34,c.muted)
  ui.text(self,x,bottom+53,p.before.detail.." · "..p.before.year.." Г.",.49,c.text)
  ui.box(self,x,bottom+40,w-32,1,c.border)
  ui.text(self,x,bottom+29,e.detail.." · "..e.year.." Г.",.52,c.accent)
  ui.text(self,x,bottom+11,"МЕСТО И АВТОР ОТКРЫТИЯ НЕ ЗАПИСАНЫ",.38,c.muted)
 end
 return true
end
return M
