-- Strictly a read-only illustration of the archived local witness.
-- This does not produce a species recipe, a body of an individual, or a
-- quantified morphometric result. All parts use the existing nornik kit.
local View=require "scripts.local_nornik_view"
local Burrow=require "hybrid.story_burrow_shape"
local Morph=require "hybrid.story_morphology"
local Board=require "scripts.lineage_board"
local M={}
function M.read(w,id)
 local evidence=View.read(w,id)
 if not evidence then return end
 -- Neutral reference pose, same exact authored broad parts for both
 -- figures, not evidence of the historic temperature/ground or a new trait.
 local function reference()
  return Burrow.plan({temperature=.5,moisture=.5},{thermal_optimum=.5,mobility=.30},"warm_burrow",function()return .5 end)
 end
 local base,braced=reference(),reference()
 for _,p in ipairs(braced.parts)do
  if p.sprite=="burrow_fore" then
   -- Keep the bottom/ground anchor while shortening both fore limbs.
   -- The numerical exaggeration is editorial, NOT a measured length.
   local old=p.h
   p.h=p.h*.67
   p.y=p.y-(old-p.h)*.5
   p.w=p.w*1.14
  end
 end
 return {evidence=evidence,base=base,braced=braced}
end
function M.draw(s,id,x,y,w,h,ui)
 local d=M.read(s.world,id);if not d then return false end
 local c=ui.colors
 local width=(w-12)*.5
 local area_h=h-46
 local body_area=width*.60-3
 local a,b=Board.fit_art(d.base.ratio,d.base,body_area,area_h),Board.fit_art(d.braced.ratio,d.braced,body_area,area_h)
 if not a or not b then return false end
 local scale=math.min(a.height,b.height)
 -- An enlarged study of that very same near forelimb makes the distinction
 -- readable on a phone. Both insets share one scale and ground anchor.
 local fore={}
 for i,plan in ipairs{d.base,d.braced}do
  for _,p in ipairs(plan.parts)do if p.sprite=="burrow_fore" then fore[i]=p end end
 end
 if not(fore[1] and fore[2]) then return false end
 local close_w,close_h=width*.37-5,area_h-10
 local close_scale=math.min(close_w/(d.base.ratio*math.max(fore[1].w,fore[2].w)),
    close_h/math.max(fore[1].h,fore[2].h))
 local root_w=scale*d.base.ratio
 -- Common fit and pose, never normalize each animal to a different size.
 local dx,dy=a.dx*scale/a.height,a.dy*scale/a.height
 ui.box(s,x,y,w,h,c.panel_alt)
 ui.text(s,x,y+h*.5-8,("СЕКТОР %d · ЭСКИЗ, НЕ ИЗМЕРЕНИЕ"):format(d.evidence.site),.38,c.selected)
 for i,plan in ipairs{d.base,d.braced}do
  local cx=x+(i==1 and -1 or 1)*(width+4)*.5
  local yy=y+5
  ui.box(s,cx,yy,width,area_h,c.panel)
  local node=Morph.mount(plan,cx-width*.19+dx,yy+dy,root_w,scale,{1,1,1,1},{portrait=true})
  s.nodes[#s.nodes+1]=node
  local paw=fore[i]
  local px,foot=cx+width*.30,yy-area_h*.5+4
  local pw,ph=paw.w*plan.ratio*close_scale,paw.h*close_scale
  ui.box(s,px,yy,close_w+4,area_h-3,c.panel_alt)
  ui.box(s,px,foot,close_w+2,1,c.border)
  local inset=ui.box(s,px,foot+ph*.5,pw,ph,vmath.vector4(1,1,1,1))
  gui.set_texture(inset,"story_fauna");gui.play_flipbook(inset,paw.sprite)
  ui.text(s,cx,yy-area_h*.5-8,i==1 and "БАЗОВЫЙ ОБРАЗ" or "ЧАСТЬ ПОТОМКОВ",.35,c.text)
 end
 ui.text(s,x,y-h*.5+7,"КОРОТКИЕ ОПОРНЫЕ ПЕРЕДНИЕ ЛАПЫ · УВЕЛ.",.35,c.muted)
 return true
end
return M
