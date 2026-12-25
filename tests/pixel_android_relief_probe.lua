-- Real bounded material worker in the Android diagnostic gate. GUI/texture
-- upload are mocked; this does not demonstrate a rendered Android frame.
local E=require 'scripts.eon'
local Surface=require 'pixel.surface_climate'
local F=require 'pixel.material_field'
F.WIDTH,F.HEIGHT=128,32
local time=0
package.loaded.socket={gettime=function()time=time+.0025;return time end}
local Scene=require 'pixel.scene'
local Camera=require 'pixel.approach'
sys={get_config_int=function(k,d)
 if k=="eon.experimental_material_field" or k=="eon.experimental_relief_field" or k=="eon.android_relief_probe" then return 1 end
 return d
end}
hash=function(x)return x end
local buffers=0
buffer={VALUE_TYPE_UINT8=1,create=function(n)buffers=buffers+1;return {N=n,x={}}end,get_stream=function(a)return a.x end}
graphics={TEXTURE_FORMAT_RGBA=1,TEXTURE_TYPE_2D=2}
local normal="/eon_geographic_relief.texturec"
local dual="/eon_geographic_relief_albedo.texturec"
local ids={[normal]=9,[dual]=8}
local messages,calls,allocs={}, {}, {}
msg={post=function(_,name,data)messages[#messages+1]=data end}
resource={
 create_texture=function(path)assert(ids[path] and not allocs[path]);allocs[path]=true;return path end,
 set_texture=function(path,params,data)
  assert(allocs[path] and #data.x==F.WIDTH*F.HEIGHT*4)
  calls[#calls+1]=path
 end,
 get_texture_info=function(path)
  local h=type(path)=="number" and path or assert(ids[path])
  return {handle=h,width=F.WIDTH,height=F.HEIGHT,mipmaps=1}
 end
}
local function fresh()
 local w=E.WorldGen.generate(87867631)
 local job={seed=w.meta.seed,world=w,snapshot=Surface.snapshot(w,false),done=true,facts={yaw=.785398,pitch=.34}}
 job.cam=Camera.new(job)
 return job
end
local s=fresh()
local self={pixel_job=s,world=s.world,view='map',layer='biome',paused=false,selected_region=59,android_probe=true}
local stamp=E.Save.boundary_stamp(s.world);assert(stamp)
for i=1,10 do Scene.tick(self,0)end
assert(#messages==0 and #calls==0 and buffers==0)
self.paused=true;self.selected_region=1
for i=1,10 do Scene.tick(self,0)end
assert(#messages==0 and #calls==0 and buffers==0)
self.selected_region=59
for i=1,10 do Scene.tick(self,0)end
assert(s.android_relief_probe and s.android_relief_stamp==stamp and #messages==1 and #calls==0 and buffers==0)
assert(messages[1].proof_layer=="biome" and not messages[1].material and not messages[1].relief)
self.layer="migration"
Scene.tick(self,0)
assert(s.android_relief_armed and s.material_work and not s.material_done)
local work=s.material_work
self.layer="temperature";s.cam.theme="diagnostic"
for i=1,2 do Scene.tick(self,0)end
assert(s.material_work==work and work.owner==s and work.probe_steps>1 and not s.material_done)
self.paused=false
local slices=work.probe_steps
for i=1,10 do Scene.tick(self,0)end
assert(work.probe_steps==slices and #calls==0)
self.paused=true
for i=1,300 do Scene.tick(self,0);if s.material_done then break end end
assert(s.material_done and s.material_handle==8 and s.relief_handle==9 and #calls==2 and buffers==2)
assert(calls[1]==normal and calls[2]==dual and #messages==2 and messages[2].proof_layer=="temperature")
assert(messages[2].material==8 and messages[2].relief==9 and messages[2].theme=="diagnostic")
assert(messages[1].yaw==messages[2].yaw and messages[1].pitch==messages[2].pitch and messages[1].zoom==messages[2].zoom)
assert(E.Save.boundary_stamp(s.world)==stamp)
self.layer="biome";s.cam.theme=nil
for i=1,10 do Scene.tick(self,0)end
assert(#calls==2 and #messages==2)
local s2=fresh()
self.pixel_job,self.world=s2,s2.world;self.selected_region=1
for i=1,10 do Scene.tick(self,0)end
assert(not s2.android_relief_probe and #calls==2 and buffers==2)
print("PASS: baseline paused r59 only; arms on ordinary Migration; same world worker progresses on theme, pauses when unpaused, one pair only, preserves stamp, no unarmed restart.")

-- Full-size source test under conservative mocked SwiftShader cadence.
-- Actual run 51567606576: 5.93 paused updates/s, coast sample ~32.8us;
-- charge EVERY coroutine work unit (including color-only yields) 2.5ms,
-- or >39us/sample for a 64-pixel unit. No real timing/FPS claim.
local ffi=require "ffi"
local Tiles=require "pixel.tiles"
F.WIDTH,F.HEIGHT=1024,512
local quantum=.0025
local now=0
package.loaded.socket.gettime=function() now=now+quantum;return now end
local begin=os.clock()
local original_sample=Tiles.relief_material_sampler
local samples,colors=0,0
Tiles.relief_material_sampler=function(...)
 local sample,color=original_sample(...)
 return function(...) samples=samples+1;return sample(...) end,
  function(...) colors=colors+1;return color(...) end
end
buffers=0;calls={};allocs={};messages={}
local uploaded={}
buffer.create=function(n)
 assert(n==1024*512);buffers=buffers+1
 return {x=ffi.new("uint8_t[?]",n*4+1)}
end
resource.set_texture=function(path,params,data)
 assert(allocs[path] and params.width==1024 and params.height==512)
 calls[#calls+1]=path;uploaded[path]=ffi.string(data.x+1,F.WIDTH*F.HEIGHT*4)
end
local s3=fresh()
self={pixel_job=s3,world=s3.world,view="map",layer="biome",paused=true,selected_region=59,android_probe=true}
stamp=E.Save.boundary_stamp(s3.world)
Scene.tick(self,0)
assert(s3.android_relief_probe and not s3.android_relief_armed and samples==0 and buffers==0 and #messages==1)
for i=1,20 do Scene.tick(self,0)end
assert(samples==0 and buffers==0 and #messages==1)
self.layer="migration"
Scene.tick(self,0)
local fullwork=assert(s3.material_work)
assert(s3.android_relief_armed and buffers>0)
self.layer="biome"
-- The 300s acceptance deadline is unchanged. Use just 240s here, which
-- leaves 60s of margin at the measured 5.93 Hz; this is a model, not native.
local count=1
for i=1,math.floor(240*5.93)-1 do
 count=count+1
 Scene.tick(self,0)
 if s3.material_done then break end
end
assert(s3.material_done and s3.material_handle==8 and s3.relief_handle==9)
assert(fullwork.owner==s3 and samples==1024*512 and colors==1024*512)
assert(buffers==2 and #calls==2 and calls[1]==normal and calls[2]==dual)
assert(#uploaded[dual]==2*1024*1024 and #uploaded[normal]==2*1024*1024)
assert(E.Save.boundary_stamp(s3.world)==stamp)
assert(fullwork.probe_steps==count and fullwork.probe_max<=40)
assert(#messages==2 and messages[2].material==8 and messages[2].relief==9)
local observed_cpu=os.clock()-begin
-- Same exact source and snapshot with ordinary scheduling; zero effect on
-- resolution/material bits. No second hardware upload is performed.
local expected_sample,expected_color=samples,colors
samples,colors=0,0;buffers=0
local control=F.new(s3,true)
local material_data,normal_data
local ordinary_steps=0
repeat
 local status,m,n=F.step(control,s3,package.loaded.socket.gettime)
 ordinary_steps=ordinary_steps+1
 assert(status=="pending" or status=="ready")
 if status=="ready" then material_data,normal_data=m,n end
until material_data
assert(fullwork.probe_resumes==ordinary_steps and not control.probe_resumes)
assert(ordinary_steps>300*5.93 and buffers==2 and samples==expected_sample and colors==expected_color)
assert(ffi.string(material_data.x+1,2*1024*1024)==uploaded[dual])
assert(ffi.string(normal_data.x+1,2*1024*1024)==uploaded[normal])
assert(F.SLICE==.002 and F.step(F.new(s3,true),s2,package.loaded.socket.gettime,true)=="stale")
print(("PASS full 1024x512 diagnostic: %d samples, %d colors, %d slices, modeled %.2fs at 5.93Hz, max modeled %.2fms, real local CPU %.3fs; ordinary 2ms=%d slices; both RGBA buffers byte identical"):format(
 expected_sample,expected_color,count,count/5.93,fullwork.probe_max,observed_cpu,ordinary_steps))
