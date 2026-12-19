-- Read-only bridge from the live EON world, not a second simulator.
local M={}
local Rules=require "scripts.situation_rule_catalog"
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
-- Only linked real native K2 town/society receipts justify a habitat label.
function M.k2_habitat(town,society)
 if type(town)~="table" or type(society)~="table" or type(society.id)~="string"
    or town.civilization_id~=society.id
    or type(town.population)~="number" or not (town.population>0 and town.population<math.huge)
    or society.extinct then return nil end
 local site,place,people=town.region_id,town.k2_local,society.k2_community
 if type(site)~="number" or site<=0 or site%1~=0
    or type(place)~="table" or place.version~=1
    or type(place.founding)~="table" or place.founding.region_id~=site
    or type(people)~="table" or people.version~=1 or people.habitat~=place.habitat or people.site~=site
 then return nil end
 if place.habitat=="k2:subglacial-community-v1" then return "subglacial" end
 if place.habitat=="k2:tidal-community-v1" then return "tidal" end
end

function M.under_ice(town,society)
 return M.k2_habitat(town,society)=="subglacial"
end

-- The display describes an actual local ration, never a forecast or trade.
function M.k2_ration(town,kind)
 local ration=town.k2_local.last_upkeep
 local source=kind=="subglacial" and "kalduzh_dark_mats" or kind=="tidal" and "cyanobacteria"
 if not source or type(ration)~="table" or ration.region_id~=town.region_id or ration.source_id~=source
    or type(ration.year)~="number" or ration.year<1 or ration.year%1~=0
    or type(ration.season)~="number" or ration.season<1 or ration.season>4 or ration.season%1~=0
    or type(ration.amount)~="number" or ration.amount<0 or ration.amount>=math.huge
    or type(ration.requested)~="number" or not (ration.requested>0 and ration.requested<math.huge)
    or ration.amount~=ration.amount or ration.amount>ration.requested then return nil end
 return ration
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
  -- The old from/to pair says nothing about the materials debit. Only draw
  -- proven current-year directions whose original endpoints are still here.
  if r.year==world.meta.year then
   for _,fact in ipairs(Rules.trade_postings(r)) do
    local src,dst=fact.actors[1],fact.actors[2]
    if by[src.id] and by[dst.id] and by[src.id].region_id==src.region_id and by[dst.id].region_id==dst.region_id then
     routes[#routes+1]={year=r.year,from=src.region_id,to=dst.region_id,
      source=src.id,recipient=dst.id,resource=fact.resource,amount=fact.amount}
    end
   end
  end
 end
 return towns,routes
end
-- A right is not a timed movement. Show only a live, signed right that has
-- never been fulfilled, and only from one of its exact settlement regions.
function M.unused_passages(world,region,towns)
 local out={}
 if not region then return out end
 local Turn=require "scripts.civilization_turn"
 local rights=Turn.passage_rights(world)
 if #rights==0 then return out end
 local year=world.meta.year
 local signed,fulfilled={},{}
 for _,row in ipairs(Turn.passage_journal(world)) do
  local d=row.data
  if type(d)=="table" and type(d.id)=="string" and type(row.year)=="number"
   and row.year<=year then
   if row.kind=="passage_signed" then signed[d.id]=row
   elseif row.kind=="passage_traded" or row.kind=="passage_trained" then fulfilled[d.id]=true end
  end
 end
 local by={}
 for _,t in ipairs(towns) do by[t.id]=t.region_id end
 local map=world.planet.map.regions
 for _,p in ipairs(rights) do
  local sign=signed[p.id]
  if (p.from==region or p.to==region) and sign and not fulfilled[p.id]
   and (p.mode=="materials" or p.mode=="schools") and p.from~=p.to
   and by[p.source]==p.from and by[p.recipient]==p.to and map[p.from] and map[p.to]
   and sign.region_id==p.to and sign.data.destination==p.from and sign.data.mode==p.mode
   and sign.data.town==p.recipient and sign.data.other==p.source
   and type(sign.data.measure)=="table" and sign.data.measure.until_year==p.until_year then
   out[#out+1]=p
  end
 end
 return out
end
-- The town badge is a local account, not a reconstruction of a journey.
function M.deliveries(routes,town_id)
 local rows={}
 for _,r in ipairs(routes) do
  if r.source==town_id or r.recipient==town_id then
   local received=r.recipient==town_id
   local resource=r.resource=="food" and "Пища" or "Материалы"
   local other=received and r.from or r.to
   rows[#rows+1]={resource=r.resource,label=resource..(received and " из " or " в ")..other}
  end
 end
 return rows
end
-- Historical food navigation remains available on saves without postings.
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
