-- Real camera, map sector picking, stream scheduling and habitat data. Mock native upload only.
sys={get_config_int=function(_,v)return v end}
vmath={vector3=function(x,y,z)return {x=x,y=y,z=z} end}
hash=function(x)return x end
buffer={VALUE_TYPE_FLOAT32=0,create=function()return {position={},color={}} end,get_stream=function(d,k)return d[k] end}
resource={set_buffer=function()end}
package.loaded.socket={gettime=function()return 0 end}
local E=require "scripts.eon"
local Patch=require "pixel.patch"
local Camera=require "pixel.approach"
local Scene=require "pixel.scene"
local Obs=require "pixel.observations"
local function near(a,b) return math.abs(a-b)<1e-8 end
-- Run real ring assignment + crossing without retaining millions of Lua-table vertices.
Patch.chunk=function(ctx,i,j)
 local function bed(x,z)
  local d=Patch.direction(ctx,x,z)
  local h=ctx.sample(d.x,d.y,d.z)
  return math.max(0,h*79)
 end
 return {},{bed=bed}
end
local function run(seed,id,x,z)
 local w=E.WorldGen.generate(seed)
 local map=w.planet.map
 local initial=E.Save.boundary_stamp(w)
 local cam=Camera.new({facts={yaw=0,pitch=0},world=w})
 local p={x=0,y=0,radius=1,cam=cam}
 local host={pixel_map_node=true,pixel_paint=p,world=w,selected_region=id}
 local function visit()
  Scene.toggle(host)
  for n=1,160 do Camera.step(cam,.06,true);if cam.mode=="ground" then break end end
  assert(cam.mode=="ground")
 end
 local function leave()
  Scene.toggle(host)
  for n=1,80 do Camera.step(cam,.06,true) end
  assert(cam.mode=="orbit")
  p.yaw,p.pitch=cam.yaw,cam.pitch
 end
 visit()
 cam.wantx,cam.wantz=x,z
 for n=1,750 do Camera.step(cam,.06,true) end
 assert(near(cam.x,x) and near(cam.z,z))
 local h=cam.surface_y
 local old=cam.stream
 leave()
 local yaw,pitch=cam.yaw,cam.pitch
 assert(not Scene.pick(host,{x=3,y=0}))
 visit()
 print("return",seed,id,x,z,cam.x,cam.z,cam.target_yaw-yaw,cam.target_pitch-pitch)
 assert(near(cam.x,x) and near(cam.z,z) and near(cam.target_yaw,yaw) and near(cam.target_pitch,pitch))
 assert(cam.stream~=old and old.dead and cam.stream.ctx~=old.ctx)
 local d=Patch.direction(cam.stream.ctx,x,z)
 local _,wet,temp=cam.stream.ctx.sample(d.x,d.y,d.z)
 assert(near(cam.air_moisture,wet) and near(cam.air_temperature,temp))
 assert(near(cam.surface_y,h) and cam.stream.grid[cam.stream.cx..":"..cam.stream.cz])
 for _,mode in ipairs(math.abs(x)>800 and {} or {"same-biome","same-theme","other-biome","history"}) do
  leave()
  local target=mode=="other-biome" and id+1 or id
  if mode=="history" then Camera.focus(cam,w,map.regions[target])
  else
   local sx,sy,vis=Obs.project(map,map.regions[target],p.yaw,p.pitch)
   assert(vis>0)
   p.theme=mode=="same-theme"
   assert(Scene.pick(host,{x=sx,y=sy})==target)
  end
  host.selected_region=target
  visit()
  assert(cam.x==0 and cam.z==0)
  cam.wantx,cam.wantz=x,z
  for n=1,750 do Camera.step(cam,.06,true) end
 end
 -- The bookmark must not be interpreted on a different loaded world, even with the same seed.
 leave()
 host.world=E.WorldGen.generate(seed)
 visit()
 assert(cam.x==0 and cam.z==0)
 assert(initial==E.Save.boundary_stamp(w))
end
run(87867631,59,77.7,0)
run(104729,35,-140,62)
run(104729,35,899,-899)
print("PASS: real re-entry, both signed axes and explicit same/other region selections; save unchanged")
