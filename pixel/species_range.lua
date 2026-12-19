-- An observation of the chosen population at this turn, never movement.
local Observations=require "pixel.observations"
local M={}

function M.visible(map,paint,species)
 local rows,occupied,home,peak={},0,nil,0
 if not species or species.extinct or not species.populations then return rows,occupied end
 local scale=paint.radius*(paint.cam.zoom or 1)
 for i,r in ipairs(map.regions) do
  local amount=species.populations[i]
  if type(amount)=="number" and amount>0 and amount<math.huge then
   occupied=occupied+1
   -- Keep the first maximum, as in Observatory.species_home. Never substitute
   -- a smaller near-side colony if the actual largest one is out of sight.
   if amount>peak then home,peak=r.id,amount end
   local x,y,z=Observations.project(map,r,paint.yaw,paint.pitch)
   x,y=x*scale,y*scale
   local clearance=math.min(scale,paint.radius)-math.sqrt(x*x+y*y)
   if z>.055 and clearance>=3 then
    rows[#rows+1]={region=r.id,amount=amount,x=paint.x+x,y=paint.y+y,clearance=clearance}
   end
  end
 end
 local badge
 for _,row in ipairs(rows) do
  -- Relative to this species' global maximum, never to the current viewport.
  row.diameter=math.min(row.clearance*2-2,3.8+9*math.sqrt(row.amount/peak))
  if row.region==home and row.clearance>=17 then badge=row end
 end
 return rows,occupied,badge,home
end

function M.draw(self,paint,a,species)
 if not species then return "ВИД НЕ ВЫБРАН" end
 if species.extinct then return "ВЫБРАННЫЙ ВИД ВЫМЕР" end
 local rows,occupied,badge=M.visible(self.world.planet.map,paint,species)
 local V=vmath.vector4
 local dark,bright=V(.022,.072,.10,.95),V(.55,1,.84,1)
 for _,p in ipairs(rows) do
  if p~=badge then
   local d=p.diameter
   a.pie(self,p.x,p.y,d+2,d+2,dark)
   a.pie(self,p.x,p.y,d,d,bright)
  end
 end
 if badge then
  a.pie(self,badge.x,badge.y,33,33,bright)
  a.pie(self,badge.x,badge.y,30,30,dark)
  a.portrait(self,species,badge.x,badge.y,28)
 end
 if self.android_probe then
  print(("EON PIXEL RANGE seed=%d year=%d species=%s visible=%d occupied=%d illustrated=%s"):
    format(self.world.meta.seed,self.world.meta.year,tostring(species.id),#rows,occupied,tostring(badge and badge.region)))
 end
 if occupied==0 then return "НЕТ НАБЛЮДАЕМЫХ ПОПУЛЯЦИЙ" end
 if #rows==0 then return "В ЭТОМ РАКУРСЕ НЕТ МЕТОК ВИДА" end
 return "КРУПНЕЕ ТОЧКА: БОЛЬШЕ ОСОБЕЙ"..(badge and "   ·   ПОРТРЕТ: КРУПНЕЙШАЯ ПОПУЛЯЦИЯ" or "")
end
return M
