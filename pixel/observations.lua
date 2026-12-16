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
-- A projected pixel tile may be ocean, but it does not locate a dwelling.
-- Only linked real native K2 town/society receipts justify a below-ice label.
function M.under_ice(town,society)
 if type(town)~="table" or type(society)~="table" or town.civilization_id~=society.id
    or type(town.population)~="number" or not (town.population>0 and town.population<math.huge)
    or society.extinct then return false end
 local site,place,people=town.region_id,town.k2_local,society.k2_community
 local habitat="k2:subglacial-community-v1"
 return type(site)=="number" and site>0 and site%1==0
    and type(place)=="table" and place.version==1 and place.habitat==habitat
    and type(place.founding)=="table" and place.founding.region_id==site
    and type(people)=="table" and people.version==1 and people.habitat==habitat and people.site==site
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
-- Only food has an unambiguous direction in the historical trade record.
-- A former delivery is not evidence that a route is still open.
function M.latest_food(world,town_id)
 local c=world.civilization
 local best
 for _,r in ipairs(c.politics and c.politics.trade_routes or {}) do
  if type(r.year)=="number" and r.year<=world.meta.year and (r.food or 0)>0 and r.from~=r.to and
      (r.from==town_id or r.to==town_id) and (not best or r.year>=best.year) then best=r end
 end
 if not best then return nil end
 local received=best.to==town_id
 local other=received and best.from or best.to
 local region
 for _,t in ipairs(c.settlements or {}) do if t.id==other then region=t.region_id;break end end
 return {year=best.year,received=received,food=best.food,region=region}
end
return M
