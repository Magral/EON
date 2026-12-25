-- Observatory records sector-to-sector movement, not the path taken.
-- Project the relation on the same rotating globe, never through its back.
local Observations=require "pixel.observations"
local Observatory=require "scripts.observatory"
local M={}
local MAX_VISIBLE=10
local MAX_RECORDED=256

local function route_points(map,row,paint,pick)
 local source,target=map.regions[row.from_region],map.regions[row.to_region]
 if not source or not target then return end
 local ax,ay,az=Observations.project(map,source,paint.yaw,paint.pitch)
 local bx,by,bz=Observations.project(map,target,paint.yaw,paint.pitch)
 if ax*bx+ay*by+az*bz<-.99 then return end
 local dx,dy,dz=bx-ax,by-ay,bz-az
 local planar=math.sqrt(dx*dx+dy*dy)
 if planar<1e-6 then return end
 -- Reversing the direction reverses the side of the projected line.
 local shift_x,shift_y=-dy/planar*1.65,dx/planar*1.65
 local scale=paint.radius*(paint.cam.zoom or 1)
 -- Reserve room for the line, chevron and small topographic silhouette.
 local edge=math.max(0,math.min(scale,paint.radius)-7)^2
 local function at(t)
  local x,y,z=ax+dx*t,ay+dy*t,az+dz*t
  local inv=1/math.sqrt(x*x+y*y+z*z)
  x,y=x*inv*scale+shift_x,y*inv*scale+shift_y
  return {x=paint.x+x,y=paint.y+y,visible=z*inv>.12 and x*x+y*y<=edge}
 end
 local points={}
 local length=0
 local function append(p)
  local n=#points
  if n>0 then
   local q=points[n]
   local vx,vy=p.x-q.x,p.y-q.y
   local span=math.sqrt(vx*vx+vy*vy)
   if span<.3 then return end
   length=length+span
  end
  p.along=length
  points[n+1]=p
 end
 local last=at(0)
 if last.visible then append(last) end
 for i=1,5 do
  local t=i/5
  local current=at(t)
  if current.visible~=last.visible then
   local lo,hi=t-.2,t
   for _=1,7 do
    local mid=(lo+hi)*.5
    if at(mid).visible==last.visible then lo=mid else hi=mid end
   end
   append(at(last.visible and lo or hi))
   if last.visible then break end
  end
  if current.visible then append(current) end
  last=current
 end
 if length<12 then return end
 local mark=length*.67
 local arrow
 for i=2,#points do
  local p,q=points[i-1],points[i]
  if mark<=q.along then
   local span=q.along-p.along
   local f=(mark-p.along)/span
   arrow={x=p.x+(q.x-p.x)*f,y=p.y+(q.y-p.y)*f,ux=(q.x-p.x)/span,uy=(q.y-p.y)/span}
   break
  end
 end
 return {row=row,points=points,arrow=arrow,weight=math.sqrt(row.amount/pick)}
end

function M.visible(world,paint,focus)
 local available=Observatory.migration_routes(world,MAX_RECORDED,focus)
 local visible={}
 for _,row in ipairs(available) do
  local path=route_points(world.planet.map,row,paint,available[1].amount)
  if path then
   visible[#visible+1]=path
   if #visible>=MAX_VISIBLE then break end
  end
 end
 return visible,#available
end

function M.draw(self,paint,a,species)
 local focus=self.migration_focus and self.selected_region or nil
 local paths,total=M.visible(self.world,paint,focus)
 local V=vmath.vector4
 local dark=V(.029,.065,.09,.91)
 local map=self.world.planet.map
 local values=Observatory.layer_values(self.world,"migration",species)
 local scale=paint.radius*(paint.cam.zoom or 1)
 local edge=math.max(0,math.min(scale,paint.radius)-8)^2
 -- The old heat layer is a selected-species amount, not necessarily
 -- one of the recorded directed routes. Preserve it as a soft dot.
 for i,value in ipairs(values) do
  if value>0 then
   local x,y,z=Observations.project(map,map.regions[i],paint.yaw,paint.pitch)
   x,y=x*scale,y*scale
   if z>.12 and x*x+y*y<=edge then
    local diameter=3+math.sqrt(value)*9
    a.pie(self,paint.x+x,paint.y+y,diameter,diameter,V(.72,.92,.79,.38+.39*value))
   end
  end
 end
 local function stroke(ax,ay,bx,by,width,color)
  local dx,dy=bx-ax,by-ay
  local n=a.box(self,(ax+bx)*.5,(ay+by)*.5,math.sqrt(dx*dx+dy*dy)+.55,width,color)
  gui.set_rotation(n,vmath.quat_rotation_z(math.atan2(dy,dx)))
 end
 local report=self.android_probe and {}
 for j=#paths,1,-1 do
  local path=paths[j]
  local arrow=path.arrow
  local outgoing=focus and focus==path.row.from_region
  local ink=outgoing and V(1,.75,.34,.92) or V(.53,.93,.99,.92)
  local width=1+path.weight*1.05
  local hx,hy,size=arrow.x,arrow.y,4+path.weight*1.6
  local tx,ty=hx-arrow.ux*size,hy-arrow.uy*size
  local lx,ly=tx-arrow.uy*size*.59,ty+arrow.ux*size*.59
  local rx,ry=tx+arrow.uy*size*.59,ty-arrow.ux*size*.59
  for pass=1,2 do
   local w=pass==1 and width+1.6 or width
   local color=pass==1 and dark or ink
   for i=2,#path.points do
    local p,q=path.points[i-1],path.points[i]
    stroke(p.x,p.y,q.x,q.y,w,color)
   end
   stroke(hx,hy,lx,ly,w,color);stroke(hx,hy,rx,ry,w,color)
  end
  if report then
   report[#report+1]=("%d:%d:%.12g"):format(path.row.from_region,path.row.to_region,path.row.amount)
   print(("EON PIXEL MIGRATION seed=%d year=%d from=%d to=%d amount=%.6f"):format(
    self.world.meta.seed,self.world.meta.year,path.row.from_region,path.row.to_region,path.row.amount))
  end
 end
 if report then
  print(("EON PIXEL MIGRATION PAINT seed=%d year=%d focus=%d routes=%s"):format(
   self.world.meta.seed,self.world.meta.year,focus or 0,table.concat(report,",")))
 end
 local where=focus and ("РЕГИОН "..focus.."  ·  ") or ""
 if #paths==0 then return where..(total>0 and "ПОТОКИ НЕ ВИДНЫ В ЭТОМ РАКУРСЕ" or "НЕТ ЗАПИСАННЫХ ПЕРЕМЕЩЕНИЙ") end
 if focus then return where.."ГОЛУБЫЕ: ПРИТОК   ·   ЯНТАРНЫЕ: ОТТОК" end
 return "СТРЕЛКИ: ВСЕ ВИДЫ   ·   ТОЧКИ: ВЫБРАННЫЙ ВИД"
end
return M
