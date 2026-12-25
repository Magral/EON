local M={}
function M.run()
 local plots=require "pixel.slope_plots"
 local step=.648
 -- Reproducible small terraces: the regular two-to-four unit foundation
 -- exceeds the ordinary two-step grade, but compact pads can be enclosed.
 local function shelf(x,z)
  local y=12+math.floor(x*1.35+.5)/3
  return y,nil,y
 end
 local first=plots.find(shelf,0,0,19,8,step)
 local again=plots.find(shelf,0,0,19,8,step)
 assert(#first>=3 and #first==#again)
 for k,p in ipairs(first) do
  local q=again[k]
  assert(p.x==q.x and p.z==q.z and p.hi==q.hi and p.hi-p.lo<=1.34)
  for n=1,k-1 do
   local r=first[n]
   assert(math.abs(p.x-r.x)>=p.w+r.w+.55 or math.abs(p.z-r.z)>=p.d+r.d+.55)
  end
 end
 local function unsupported(x,z)
  -- Narrow breaks in the soil missed by corner-only sampling.
  return math.floor((x+.10)/step)%3==0 and 0 or 10
 end
 for _,unsafe in ipairs({
  unsupported,
  function(x) return 300+10*x end, -- Dry does not imply buildable.
  function() return 5,true,5 end,
  function() return nil end,
  function() return 0 end,
 }) do assert(#plots.find(unsafe,0,0,1,24,step)==0) end
 -- Exercise the same town renderer used by the globe, not only its fitter.
 local Towns=require "pixel.towns"
 local old_hash,old_buffer,old_resource,find=hash,buffer,resource,plots.find
 local calls,drawn=0,nil
 local ok,err=pcall(function()
  hash=function(s) return s end
  buffer={VALUE_TYPE_FLOAT32=0,create=function(n) return {n=n} end,get_stream=function() return {} end}
  resource={set_buffer=function(_,b) drawn=b.n end}
  plots.find=function(...) calls=calls+1;return find(...) end
  local world={meta={seed=11,year=19},planet={map={width=1,height=1,
    regions={{id=1,x=1,y=1,biome="grassland"}}},biosphere={species={}}},
    civilization={societies={},settlements={{id="s",region_id=1,population=92}}}}
  local function render(bed)
   local tile={facts={bed=bed}}
   local stream={ready=true,ctx={dir={x=0,y=0,z=1}},revision=1,grid={["0:0"]=tile}}
   -- Suppress diagnostic logging, as if this year was seen before.
   stream.town_logged_year=world.meta.year
   drawn=nil;Towns.step({mode="ground",x=0,z=0,stream=stream},world)
   return drawn
  end
  assert(render(function() return 1 end)>3 and calls==0,"retain ordinary flat plots")
  assert(render(shelf)>3 and calls==1,"inhabited slope must draw actual mesh")
  assert(render(function() return 0 end)==3 and calls==2,"no substitute housing over water")
  assert(world.civilization.settlements[1].population==92 and world.meta.year==19)
 end)
 hash,buffer,resource,plots.find=old_hash,old_buffer,old_resource,find
 assert(ok,err)
end
return M
