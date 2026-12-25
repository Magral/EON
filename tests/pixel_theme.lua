local E=require "scripts.eon"
local O=require "scripts.observatory"
local Observation=require "pixel.observations"
local T=require "pixel.theme"
local world=E.WorldGen.generate(87867631)
local map=world.planet.map
local stamp=assert(E.Save.boundary_stamp(world))
local v4=function(...) return {...} end
for _,mode in ipairs{"temperature","moisture","biomass","competition","disease","disaster"} do
 assert(T.supported(mode,map))
 local values=O.layer_values(world,mode)
 local b=T.pack(values,function(v) return {x=v,y=1-v,z=.3} end)
 local decode=T.decode(b,v4)
 assert(#b==384 and #decode==32)
 for i=1,128 do
  local packed=decode[math.floor((i-1)/4)+1][(i-1)%4+1]
  assert(math.floor(packed/65536)==math.floor(values[i]*255+.5))
  assert(math.floor(packed/256)%256==math.floor((1-values[i])*255+.5))
  assert(packed%256==77)
 end
end
assert(stamp==E.Save.boundary_stamp(world))
assert(not T.supported("species",map) and not T.supported("temperature",{width=12,height=8,regions={}}))
assert(not T.pick(.91,.91,0,0))
for _,pose in ipairs({{0,0},{.4,.6},{-3.1,-.8},{math.pi,0},{1.4,1.35},{-1.6,-1.35}}) do
 for _,r in ipairs(map.regions) do
  for _,inset in ipairs({-.48,0,.48}) do
   local x,y,z=Observation.project(map,{x=r.x+inset,y=r.y-inset},pose[1],pose[2])
   if z>.06 then assert(T.pick(x,y,pose[1],pose[2])==r.id) end
  end
 end
end
print("PASS native theme assets: existing six values, 384 bytes, parity at sector borders/poles, unchanged saved state")
