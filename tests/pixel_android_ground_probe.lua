local ffi=require "ffi"
vmath={vector3=function(x,y,z)return {x=x,y=y,z=z} end}
sys={get_config_int=function(_,d)return d end}
hash=function(x)return x end
package.loaded.socket={gettime=os.clock}
buffer={VALUE_TYPE_FLOAT32=1,VALUE_TYPE_UINT8=2,create=function(n,spec)
 local d={n=n}
 for _,a in ipairs(spec)do d[a.name]=ffi.new((a.type==1 and "float" or "uint8_t").."[?]",n*a.count+1)end
 return d
end,get_stream=function(d,k)return d[k]end,
copy_buffer=function(dst,i,src,j,n)
 for k,s in pairs({position=3,color=4})do ffi.copy(dst[k]+i*s+1,src[k]+j*s+1,n*s*4)end
end}
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local Surface=require "pixel.surface_climate"
local Tiles=require "pixel.tiles"
local Patch=require "pixel.patch"
local Obs=require "pixel.observations"
local function legacy()
 local w=assert(W.new_standard(87867631,false));local rng=E.RNG.for_biosphere(w);local guard=0
 while w.meta.year<224 or w.planet.climate.season_index~=4 do
  assert(w.meta.year<=224)
  local was_pending=w.creator.pending
  E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
  if not was_pending and w.creator.pending then
   for _,o in ipairs(E.Creator.options(w,w.creator.pending))do
    if o.cost==0 or w.creator.influence>=o.cost then assert(E.Creator.choose(w,w.creator.pending.id,o.id));E.Chronicle.collect(w);break end
   end
  end
  guard=guard+1;assert(guard<1000)
 end
 assert(E.Save.boundary_stamp(w)=="3f19ac3b")
 return w
end

local Twn,Stream,Camera,Scene=require "pixel.towns",require "pixel.stream",require "pixel.approach",require "pixel.scene"
local f32=ffi.new("float[1]")
vmath.vector3=function(x,y,z)f32[0]=x;x=tonumber(f32[0]);f32[0]=y;y=tonumber(f32[0]);f32[0]=z;z=tonumber(f32[0]);return{x=x,y=y,z=z}end
local conf={}
sys.get_config_int=function(k,d)return conf[k] or d end
sys.get_engine_info=function()return {is_debug=not not conf.debug}end
resource={set_buffer=function()end}
local w=legacy()
local job={world=w,facts={yaw=0,pitch=0},seed=w.meta.seed,material_handle=7,relief_handle=9,
 android_relief_stamp=E.Save.boundary_stamp(w)}
local snapshot=Surface.snapshot(w,true)
for _,flags in ipairs({{debug=true}, {debug=true,android_probe=1}, {debug=true,android_continuous_ground_probe=1}, {android_probe=1,android_continuous_ground_probe=1}}) do
 conf={debug=flags.debug,["eon.android_probe"]=flags.android_probe,["eon.android_continuous_ground_probe"]=flags.android_continuous_ground_probe}
 local c=Camera.new(job);assert(Camera.toggle(c,w,w.planet.map.regions[59],snapshot));assert(not c.stream.ctx.android_ground_probe and not c.stream.ctx.continuous_ground)
end
conf={debug=true,["eon.android_probe"]=1,["eon.android_continuous_ground_probe"]=1}
local c0=Camera.new(job);assert(Camera.toggle(c0,w,w.planet.map.regions[60],snapshot));assert(not c0.stream.ctx.android_ground_probe)
local c=Camera.new(job);assert(Camera.toggle(c,w,w.planet.map.regions[59],snapshot));assert(c.stream.ctx.android_ground_probe and c.stream.ctx.continuous_ground)
local s=c.stream
s.grid={};s.ready=true;s.revision=1;s.bounds_ok=true;s.site_world=w;s.site_year=w.meta.year
for _,pair in ipairs({{0,0},{1,0},{0,-1}}) do
 local x,z=unpack(pair);local mesh,f=Patch.chunk(s.ctx,x,z)
 local g=assert(f.android_ground);assert(g.vertices==mesh.n and g.corners>0 and g.removed>0 and g.land==21025)
 s.grid[x..":"..z]={mesh=mesh,facts=f}
 print("ACTUAL FLOAT32 MESH",x,z,g.vertices,g.corners,g.removed,g.land)
end
c.mode="ground";c.blend=1;c.tilt=1;c.lzoom=1.52;c.zoom=13.8;c.aspect=1.46;c.yaw=c.target_yaw;c.pitch=c.target_pitch
c.surface_y=Stream.height(s,0,0)
Twn.step(c,w)
local foot=assert(s.android_ground_foot)
assert(foot.rooted and foot.modules==5 and foot.points==160 and foot.invalid==0 and foot.max_gap<=.09)
print("ACTUAL FOOT",foot.modules,foot.points,foot.invalid,foot.max_gap)
local req
for i=1,30 do local k,v=debug.getupvalue(Scene.tick,i);if k=="request" then req=v;break end end
assert(req)
local messages={}
msg={post=function(_,name,data)messages[#messages+1]=data end}
local self={world=w,view="map",layer="biome",selected_region=59,android_probe=true,paused=false}
req(self,c,true);assert(not messages[#messages].ground_probe)
self.paused=true;req(self,c,true);assert(messages[#messages].ground_probe=="center")
req(self,c,true);assert(not messages[#messages].ground_probe)
s.cx=1;c.x=77.7;c.surface_y=Stream.height(s,c.x,0)
req(self,c,true);assert(messages[#messages].ground_probe=="pan")
assert(Camera.toggle(c,w,w.planet.map.regions[59],snapshot));assert(c.mode=="up")
for i=1,100 do Camera.step(c,.065,true) end
assert(c.mode=="orbit" and c.return_site.x==77.7)
assert(E.Save.boundary_stamp(w)==job.android_relief_stamp)
print("PASS: actual r59 diagnostic scope, emitted geometry / stock modules / all foundation support points / same stamp and panned return; mocked request only, not Android rendering")
