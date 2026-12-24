-- Real scheduler and source sampling through the scene. The renderer and
-- resource upload are mocked; Mesa comparisons exercise actual shaders.
local E=require 'scripts.eon'
local Surface=require 'pixel.surface_climate'
local F=require 'pixel.material_field'
F.WIDTH,F.HEIGHT=128,32
local time=0
package.loaded.socket={gettime=function()time=time+.001;return time end}
local Scene=require 'pixel.scene'
local Camera=require 'pixel.approach'
local enabled=false
sys={get_config_int=function(k,d)if k=='eon.experimental_material_field' then return enabled and 1 or 0 end return d end}
hash=function(x)return x end
buffer={VALUE_TYPE_UINT8=1,create=function(n)return {N=n,x={}}end,get_stream=function(a)return a.x end}
graphics={TEXTURE_FORMAT_RGBA=1,TEXTURE_TYPE_2D=2}
local messages,uploads,allocs={},0,0
msg={post=function(_,name,data)messages[#messages+1]=data end}
local fail=false
resource={
 create_texture=function()allocs=allocs+1;return 'path' end,
 set_texture=function(path,params,data)
  assert(path=='path' and params.width==128 and params.height==32 and #data.x==128*32*4)
  if fail then error('simulated unavailable GPU') end
  uploads=uploads+1
 end,
 get_texture_info=function()return {handle=7}end
}
local function world(seed)
 local w=E.WorldGen.generate(seed)
 local job={seed=seed,world=w,snapshot=Surface.snapshot(w,false),done=true,facts={yaw=0,pitch=0}}
 job.cam=Camera.new(job)
 return job
end
local s1=world(87867631)
local self={pixel_job=s1,world=s1.world,view='map',layer='biome',paused=true}
for i=1,10 do Scene.tick(self,0)end
assert(s1.material_work==nil and uploads==0 and #messages==0)
enabled=true
Scene.tick(self,0);assert(s1.material_work and not s1.material_handle)
local s2=world(3874973)
self.pixel_job,self.world=s2,s2.world
for i=1,6 do Scene.tick(self,0)end
assert(s2.material_work and not s2.material_handle)
self.paused=false
local work=s2.material_work
for i=1,20 do Scene.tick(self,0)end
assert(work==s2.material_work and uploads==0)
self.paused=true
for i=1,300 do Scene.tick(self,0);if s2.material_done then break end end
assert(s2.material_handle==7 and allocs==1 and uploads==1 and #messages==1)
assert(messages[1].seed==3874973 and messages[1].material==7 and not s1.material_handle)
local s3=world(104729)
self.pixel_job,self.world=s3,s3.world
fail=true
for i=1,300 do Scene.tick(self,0);if s3.material_done then break end end
assert(s3.material_done and s3.material_handle==nil and allocs==1 and uploads==1 and #messages==1)
print("PASS: default off, stale world rejected, paused-only, exactly one allocation, successful atomically bound same-owner upload, failing upload untouched")
