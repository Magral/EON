-- Real bounded material worker in the Android diagnostic gate. GUI/texture
-- upload are mocked; this does not demonstrate a rendered Android frame.
local E=require 'scripts.eon'
local Surface=require 'pixel.surface_climate'
local F=require 'pixel.material_field'
F.WIDTH,F.HEIGHT=128,32
local time=0
package.loaded.socket={gettime=function()time=time+.0005;return time end}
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
for i=1,10 do Scene.tick(self,0)end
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
