-- Isolated resource/renderer mock: check that the experimental second
-- texture never allocates without both switches and is published together.
local E=require 'scripts.eon'
local Surface=require 'pixel.surface_climate'
local F=require 'pixel.material_field'
F.WIDTH,F.HEIGHT=128,32
local time=0
package.loaded.socket={gettime=function()time=time+.001;return time end}
local Scene=require 'pixel.scene'
local Camera=require 'pixel.approach'
local material,relief=false,false
sys={get_config_int=function(k,d)
 if k=='eon.experimental_material_field' then return material and 1 or 0 end
 if k=='eon.experimental_relief_field' then return relief and 1 or 0 end
 return d
end}
hash=function(x)return x end
local buffers=0
buffer={VALUE_TYPE_UINT8=1,create=function(n)buffers=buffers+1;return {N=n,x={}}end,get_stream=function(a)return a.x end}
graphics={TEXTURE_FORMAT_RGBA=1,TEXTURE_TYPE_2D=2}
local base="/eon_geographic_material.texturec"
local normal="/eon_geographic_relief.texturec"
local dual="/eon_geographic_relief_albedo.texturec"
local handles={[base]=7,[normal]=9,[dual]=8}
local messages,calls,allocs,storage={},{},{},{}
msg={post=function(_,name,data)messages[#messages+1]=data end}
local fail
resource={
 create_texture=function(path)assert(not allocs[path]);allocs[path]=true;return path end,
 set_texture=function(path,params,data)
  assert(allocs[path] and params.width==128 and params.height==32 and #data.x==128*32*4)
  calls[#calls+1]=path
  -- Model an update that writes bytes BEFORE reporting failure. The old
  -- field-only GPU object must survive failures of either new upload.
  local copy={};for i,v in ipairs(data.x) do copy[i]=v end
  storage[path]=copy
  if path==dual then
   assert(storage[normal] and #storage[normal]==#copy)
   for i=4,#copy,4 do assert(storage[normal][i]==copy[i]) end
  end
  if fail==path then error('simulated partially-written GPU upload') end
 end,
 get_texture_info=function(path)return {handle=assert(handles[path])}end
}
local function world(seed)
 local w=E.WorldGen.generate(seed)
 local job={seed=seed,world=w,snapshot=Surface.snapshot(w,false),done=true,facts={yaw=0,pitch=0}}
 job.cam=Camera.new(job)
 return job
end
local s1=world(3874973)
local self={pixel_job=s1,world=s1.world,view='map',layer='biome',paused=true}
local function run()
 for i=1,300 do Scene.tick(self,0);if self.pixel_job.material_done then break end end
 assert(self.pixel_job.material_done)
end
relief=true
for i=1,10 do Scene.tick(self,0)end
assert(s1.material_work==nil and #calls==0 and #messages==0 and buffers==0)
material,relief=true,false
run()
assert(s1.material_handle==7 and not s1.relief_handle and buffers==1 and #calls==1 and calls[1]==base and #messages==1)
assert(not allocs[normal] and not allocs[dual])
local old=table.concat(storage[base],',')
-- Failure of either phase on the SAME owner must leave its field-only
-- data and published handle intact, including a failure after GPU writes.
relief=true;fail=normal;s1.material_done=false
run()
assert(s1.material_handle==7 and not s1.relief_handle and #calls==2 and calls[2]==normal and not allocs[dual] and #messages==1)
assert(table.concat(storage[base],',')==old)
fail=dual;s1.material_done=false
run()
assert(s1.material_handle==7 and not s1.relief_handle and #calls==4 and calls[3]==normal and calls[4]==dual and #messages==1)
assert(table.concat(storage[base],',')==old)
fail=nil;s1.material_done=false
run()
assert(s1.material_handle==8 and s1.relief_handle==9 and #calls==6 and calls[5]==normal and calls[6]==dual and #messages==2)
assert(messages[2].seed==3874973 and messages[2].material==8 and messages[2].relief==9)
assert(table.concat(storage[base],',')==old)
-- An ordinary process starting directly in dual mode allocates only the
-- two opted-in resources, never the temporary field-only proof resource.
messages,calls,allocs,storage={},{},{},{}
local s2=world(87867631)
self={pixel_job=s2,world=s2.world,view='map',layer='biome',paused=true}
run()
assert(s2.material_handle==8 and s2.relief_handle==9 and #calls==2 and calls[1]==normal and calls[2]==dual)
assert(not allocs[base] and allocs[normal] and allocs[dual] and #messages==1)
print("PASS: default off; one field-only upload; normal first; either partially-written dual upload fails without touching published base; pair published atomically; direct dual allocates just two textures")
