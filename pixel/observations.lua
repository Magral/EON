-- Read-only bridge from the live EON world, not a second simulator.
local M={}
local pi=math.pi
function M.xyz(map,region)
 local lon=((region.x-.5)/map.width-.5)*2*pi
 local lat=(.5-(region.y-.5)/map.height)*pi
 return math.sin(lon)*math.cos(lat), math.sin(lat), math.cos(lon)*math.cos(lat)
end
function M.project(map,region,yaw,pitch)
 local x,y,z=M.xyz(map,region)
 local sy,cy,sp,cp=math.sin(yaw),math.cos(yaw),math.sin(pitch),math.cos(pitch)
 return x*cy-z*sy,-x*sy*sp+y*cp-z*cy*sp,x*sy*cp+y*sp+z*cy*cp
end
function M.live(world)
 local c=world.civilization
 local towns,by={},{}
 for _,t in ipairs(c.settlements or {}) do
  if t.population>0 and world.planet.map.regions[t.region_id] then
   towns[#towns+1]=t;by[t.id]=t
  end
 end
 local routes={}
 for _,r in ipairs(c.politics and c.politics.trade_routes or {}) do
  if r.year==world.meta.year and (r.food or 0)>0 and by[r.from] and by[r.to] then
   routes[#routes+1]={year=r.year,from=by[r.from].region_id,to=by[r.to].region_id,food=r.food}
  end
 end
 return towns,routes
end
return M
