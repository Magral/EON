-- Residential art reconstruction only. Lot count and anchors come from the
-- existing settlement plan, never from an inferred district or building ledger.
local M={}
-- Dimensions/foot heights measured on isolated alpha masks. Facades are
-- drawn in their source aspect ratio; their doors describe the scale of a
-- nearby representative, not the population or a real personal activity.
local forms={
 a={id="mature_home_a",ratio=145/256,feet={{.17,.975,.24},{.84,.981,.25}},door=.142},
 b={id="mature_home_b",ratio=137/256,feet={{.12,.981,.18},{.59,.979,.18}},door=.135},
 c={id="mature_home_c",ratio=205/256,feet={{.16,.986,.23},{.83,.986,.24}},door=.150}
}
function M.eligible(p,s,view,w,h,now)
 local eng=s.science and s.science.discoveries and s.science.discoveries.engineering
 local era=s.technology and s.technology.era
 return (view=="settlement" or view=="civilization") and w>=482 and h>=205
  and p.connected_ground and p.biome=="grassland" and not p.water and not p.marine
  and p.grazer_body_ratio and s.subsistence=="pastoral" and (era==3 or era==4)
  and s.tech_level==4 and s.technologies and s.technologies[4]=="urbanism"
  and type(eng)=="number" and eng%1==0 and eng>0 and eng<=now
end
function M.form(q)
 return q.hub and forms.c or (q.h+q.roof)/q.w>=6.5 and forms.a or forms.b
end
-- One affine camera for the entire current site (habitat, previous lot
-- anchors, buildings and resident), not per-house scaling/rearrangement.
-- Clip the enlarged painting to its original frame and leave labels alone.
function M.camera(self,x,y,w,h,ui)
 local clip=ui.box(self,x,y,w,h,vmath.vector4(1,1,1,1))
 gui.set_clipping_mode(clip,gui.CLIPPING_MODE_STENCIL)
 gui.set_clipping_visible(clip,false)
 local function child(fn)
  return function(...)
   local n=fn(...)
   if n then gui.set_parent(n,clip,true) end
   return n
  end
 end
 local inner={}
 for k,v in pairs(ui) do inner[k]=v end
 inner.box=child(ui.box);inner.shadow=child(ui.shadow)
 -- Look slightly below centre, retaining the distant ridge above the homes.
 local z=1.45
 return x,y+.065*h*(z-1),w*z,h*z,inner
end
local function geometry(place,profile)
 local f=M.form(place.q)
 local width=math.min(place.w,place.h/f.ratio)
 local height=width*f.ratio
 local mirror=profile.house_light>0 and -1 or 1
 local baseline=(f.feet[1][2]+f.feet[2][2])*.5
 return f,width,height,mirror,place.y+(baseline-.5)*height
end
function M.ground(self,place,p,ui)
 local f,w,h,mirror,cy=geometry(place,p)
 local rear=place.q.row==1
 -- Only ground is shaded. This pass runs before every facade, so even
 -- projected overlapping lots cannot print their shadow on a neighbour.
 local base=place.y
 local n=ui.box(self,place.x,base-.038*h,w*1.65,h*.33,vmath.vector4(1,1,1,1))
 gui.set_material(n,"civic_home")
 gui.set(n,"building",vmath.vector4(((p.key+place.q.id*47)%113)/113,0,-4,rear and 1 or 0))
 gui.set(n,"pigment",vmath.vector4(.26,.205,.135,0))
 gui.set(n,"site_light",vmath.vector4(p.house_light,mirror*(f.feet[1][1]-.5),mirror*(f.feet[2][1]-.5),0))
 for _,foot in ipairs(f.feet) do
  ui.shadow(self,place.x+mirror*(foot[1]-.5)*w,cy+(.5-foot[2])*h-.008*h,
     w*foot[3]*1.3,h*.10,rear and .54 or .73)
 end
end
local function material(n,w,h,key,rear,ground)
 -- Use screen and local positions as a pair: n is parented to the clipping
 -- panel. Do not treat its parent-relative GUI position as a screen point.
 local p=gui.get_position(n)
 local a=gui.get_screen_position(n)
 gui.set_position(n,vmath.vector3(p.x+w,p.y+h,p.z))
 local b=gui.get_screen_position(n)
 gui.set_position(n,p)
 gui.set_material(n,"civic_painted_home")
 gui.set(n,"home_frame",vmath.vector4(a.x,a.y,b.x-a.x,b.y-a.y))
 gui.set(n,"home_grade",vmath.vector4(key,type(rear)=="number" and rear or(rear and 1 or 0),ground and 1 or 0,0))
end
-- Stage only loose meadow material, not vegetation or mining inventory.
-- Work in the *visible* crop: the wider camera otherwise buries the pieces.
function M.margin(self,hab,p,x,y,w,h,lots,ui)
 local function valid(n)return type(n)=="number" and n>=0 and n<=1 end
 if not hab or hab.biome~="grassland" or not(valid(hab.meadow_moisture) and valid(hab.meadow_relief) and valid(hab.meadow_growth)) then return end
 local rel,wet,life=hab.meadow_relief,hab.meadow_moisture,hab.meadow_growth
 local side=p.key%3==0 and 1 or -1
 local ratios={slate=330/134,["basalt-slope"]=256/121,steppe_clump=300/123,d_stones=330/118}
 local function piece(asset,u,base,height,depth,mirror)
  local ph=h*height;local pw=ph*ratios[asset]
  local sx=x+u*w*side;local sy=y+(base-.5)*h+ph*.5
  -- Keep the actual lot silhouettes, even edge lots on a narrow device.
  for _,q in ipairs(lots) do
   local _,hw,hh=geometry(q,p)
   if math.abs(sx-q.x)<(pw+hw)*.5+3 and sy+ph*.5>q.y-3 and sy-ph*.5<q.y+hh+3 then return end
  end
  local tint=asset=="steppe_clump" and vmath.vector4(.77+.08*wet,.72+.17*wet,.58+.15*wet,1) or vmath.vector4(.80,.78,.70,1)
  local n=ui.box(self,sx,sy,pw,ph,tint)
  gui.set_texture(n,"species_bank");gui.play_flipbook(n,asset)
  material(n,pw,ph,(p.key%31)/31,depth,true)
  if mirror then gui.set_scale(n,vmath.vector3(-1,1,1)) end
 end
 local drift=(p.key%13-6)*.003
 -- One near shoulder breaks the frame; a smaller separated bank turns back
 -- towards the settlement. Exposed material stays low on flatter terrain.
 -- A weathered shoulder separates the far contour from the front lots.
 -- This is a painted rock form, not a local mineral or a resource marker.
 if rel>.13 then
  piece("basalt-slope",-.376+drift,.317,.055+.24*rel,.84,p.house_light<=0)
 end
 if rel>.24 then
  piece("slate",.470+drift,-.075,.23+.17*rel,.05,p.house_light>0)
  piece("d_stones",-.343-drift,.091,.058+.035*rel,.68,p.house_light>0)
 elseif rel>.08 then
  piece("d_stones",-.421+drift,.006,.105+.24*rel,.11,p.house_light>0)
 end
 if life>0 and wet>.15 then
  local growth=math.sqrt(life)
  piece("steppe_clump",-.385-drift,.015,.055+.39*growth,.11,p.house_light>0)
  if life>.016 then piece("steppe_clump",.331+drift,.067,.024+.115*growth,.66,p.house_light<=0) end
 end
end
function M.paint(self,place,p,ui)
 local f,w,h,mirror,cy=geometry(place,p)
 local node=ui.box(self,place.x,cy,w,h,vmath.vector4(1,1,1,1))
 gui.set_texture(node,"civic_mature_homes")
 gui.play_flipbook(node,f.id)
 material(node,w,h,((p.key+place.q.id*47)%113)/113,place.q.row==1)
 if mirror<0 then gui.set_scale(node,vmath.vector3(-1,1,1)) end
 return w*f.door
end
return M
