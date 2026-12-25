-- Real procedural background, scene entry and navigation. The only omitted
-- part is Defold's actual GUI/GPU upload + raster output; no image claim.
local E=require "scripts.eon"
package.loaded.socket={gettime=os.clock}
local Scene=require "pixel.scene"
local Observations=require "pixel.observations"
local Flight=require "pixel.flight"
local Atmosphere=require "scripts.planet_atmosphere"
local PlanetMap=require "scripts.planet_map"
local Cache=require "visual_core.texture_cache"
hash=function(v)return v end
local function vec(x,y,z,w)
 return {x=x or 0,y=y or 0,z=z or 0,w=w or 0}
end
vmath={vector3=vec,vector4=vec,quat_rotation_z=function(x)return x end}
sys={get_config_int=function(k,d)return k=="eon.pixel_globe" and 1 or d end}
socket={gettime=os.clock};msg={post=function()end}
local textures,uploads,nodes,writes={},0,{},0
local width=960
local function setter(key)
 return function(n,v) assert(n and not n.deleted);n[key]=v;writes=writes+1 end
end
local function node(p,s)
 local n={position=p,size=s,enabled=true,id=#nodes+1};nodes[#nodes+1]=n;return n
end
local function upload(n,w,h,f,p,flip)
 assert(f=="rgba" and #p==w*h*4 and flip);textures[n]={w=w,h=h,p=p};if n=="eon_starfield" or n=="eon_atmospheric_rim" then uploads=uploads+1 end;return true
end
gui=setmetatable({
 get_width=function()return width end,get_height=function()return 540 end,
 new_box_node=node,new_pie_node=node,new_text_node=function(p,t)local n=node(p,vec());n.text=t;return n end,
 new_texture=function(n,...)assert(not textures[n]);return upload(n,...)end,
 set_texture_data=function(n,...)assert(textures[n]);return upload(n,...)end,
 delete_node=function(n)assert(not n.deleted);n.deleted=true end,
 get_position=function(n)return n.position end,
 get_size=function(n)return n.size end,
 set_position=setter("position"),set_size=setter("size"),set_color=setter("color"),
 set_enabled=setter("enabled"),set_texture=setter("texture"),set_layer=setter("layer"),
 set_material=setter("material"),set_text=setter("text")
},{__index=function()return function()end end})
local env=setmetatable({},{__index=_G})
setfenv(assert(loadfile("main/eon.gui_script")),env)()
local function lookup(fn,wanted,seen)
 seen=seen or {};if seen[fn]then return end;seen[fn]=true
 for i=1,200 do
  local k,v=debug.getupvalue(fn,i);if not k then break end
  if k==wanted then return v end
  if type(v)=="function" then local q=lookup(v,wanted,seen);if q then return q end end
 end
end
local draw=assert(lookup(env.init,"draw_map"));local geometry=assert(lookup(env.init,"get_geometry"))
local clear=assert(lookup(env.init,"clear_scene"))
local world=E.WorldGen.generate(1466206);local stamp=E.Save.boundary_stamp(world)
local job={world=world,seed=world.meta.seed,done=true,facts={yaw=0,pitch=0}}
local Camera=require "pixel.approach";job.cam=Camera.new(job)
local self={world=world,view="map",layer="biome",selected_region=56,pixel_job=job,nodes={},buttons={},migration_particles={},dynamic_textures={},pixel_cache=Cache.new(96,4*1024*1024),map_layers={map="biome"}, paused=true}
local function near(a,b)return math.abs(a-b)<1e-8 end
local function render()
 clear(self);draw(self,geometry(self));return assert(self.pixel_paint)
end
local function frame()
 local p=render()
 local b=assert(p.backdrop)
 assert(b.sky.texture=="eon_starfield" and b.rim.texture=="eon_atmospheric_rim")
 assert(b.sky.id<b.rim.id and b.rim.id<self.pixel_map_node.id)
 assert(near(b.rim.size.x,Atmosphere.RIM_SCALE*2*p.radius))
 assert(b.sky.enabled and b.rim.enabled)
 assert(near(self.pixel_map_node.size.x,p.radius*2.24) and near(self.pixel_map_node.size.y,p.radius*2.24))
 local before=uploads;local beforeWrites=writes
 Scene.tick(self,0);assert(writes==beforeWrites and uploads==before)
 local dx,dy,z=Observations.project(world.planet.map,world.planet.map.regions[56],p.yaw,p.pitch)
 if z>.055 then assert(Scene.pick(self,{x=p.x+p.radius*dx,y=p.y+p.radius*dy})==56)end
 return p
end
for _,w in ipairs({960,1200})do
 width=w;local p=frame();assert(uploads==2)
 assert(textures.eon_starfield.w==PlanetMap.SPACE_WIDTH and textures.eon_starfield.h==PlanetMap.SPACE_HEIGHT)
 assert(textures.eon_atmospheric_rim.w==Atmosphere.RIM_SIZE)
 assert(p.backdrop.sky.size.x<=geometry(self).map_end-geometry(self).margin)
 assert(p.backdrop.sky.size.y<=geometry(self).map_near_top-geometry(self).map_near_bottom)
 local c=p.cam
 -- Feed exact transition poses into real Scene.tick to test the decorative
 -- nodes independently of stream preparation. Camera physics is not this test.
 local oldstep=Camera.step;local pose={zoom=1.08,blend=0}
 Camera.step=function(c) c.zoom,c.blend=pose.zoom,pose.blend;return true,false end
 c.mode="down"
 Scene.tick(self,.016);local alpha=p.backdrop.rim.color.w;assert(alpha<1 and alpha>0)
 assert(near(p.backdrop.rim.size.x,2*p.radius*c.zoom*Atmosphere.RIM_SCALE))
 pose.zoom=1.44;Scene.tick(self,.016);assert(not p.backdrop.rim.enabled and not p.backdrop.sky.enabled)
 pose.zoom=13.8;pose.blend=1;Scene.tick(self,.016);assert(not p.backdrop.rim.enabled and not p.backdrop.sky.enabled)
 c.mode="ground";render();assert(not self.pixel_paint.backdrop)
 local caption=self.pixel_paint.transit_legend
 local g=geometry(self)
 assert(caption and caption.text=="ПОВЕРХНОСТЬ  ·  СЕКТОР "..self.selected_region)
 -- The planet font is 20px scaled to .49 * 1.20. Even the full 12px
 -- text line must clear the actual ground model frame and button rail.
 local label_top=caption.position.y+6
 assert(label_top<=self.pixel_map_node.position.y-self.pixel_map_node.size.y/2+.001)
 assert(label_top+4<=g.layer_y-35/2 and caption.position.y>=23)
 assert(caption.color.x>.85 and near(caption.position.x,p.x))
 c.mode="up";render();p=self.pixel_paint;assert(p.backdrop and not p.backdrop.rim.enabled)
 pose.zoom=1.18;pose.blend=0;Scene.tick(self,.016);assert(not p.backdrop.rim.enabled and p.backdrop.sky.enabled)
 pose.zoom=1;Scene.tick(self,.016);assert(p.backdrop.rim.enabled and near(p.backdrop.rim.color.w,1))
 Camera.step=oldstep;c.mode="orbit";c.zoom=1;c.blend=0
 frame();assert(uploads==2 and E.Save.boundary_stamp(world)==stamp)
 print("PASS",width,"sky",p.backdrop.sky.size.x,p.backdrop.sky.size.y,"upload names",uploads,"geo",p.x,p.y,p.radius)
end
local n=#textures.eon_starfield.p+#textures.eon_atmospheric_rim.p;assert(n==233472)
print("Same original fallback textures: 233472 RGBA bytes; no additional named slot when re-entering.")

-- Interactive visit through the usual scene/button, actual camera, queue,
-- tile commit and nine-neighbour readiness. Only the mesh payload and engine
-- uploads are stand-ins here; no Android time or native frame is inferred.
local Patch=require "pixel.patch"
local Stream=require "pixel.stream"
local true_chunk=Patch.chunk
local commits,clears,bakes=0,0,0
buffer={VALUE_TYPE_FLOAT32=1,create=function(n) return {n=n,position={},color={}} end,
 get_stream=function(b,k)return b[k]end}
resource={set_buffer=function(k,b)
 if k:match("/pixel/chunk") then
  if b.n==3 then clears=clears+1 else commits=commits+1 end
 end
end}
Patch.chunk=function(ctx,i,j)
 for _=1,5 do coroutine.yield() end
 return {n=12},{bed=function(x,z)
  local d=Patch.direction(ctx,x,z)
  return math.max(0,ctx.sample(d.x,d.y,d.z)*79)
 end}
end
-- One coroutine resume per source frame, regardless of host CPU speed.
local timer=0
package.loaded.socket.gettime=function()timer=timer+1;return timer end
msg.post=function(_,m)if m=="eon_pixel_map_bake" then bakes=bakes+1 end end
vmath.dot=function(a,b)return a.x*b.x+a.y*b.y+a.z*b.z end
vmath.cross=function(a,b)return vec(a.y*b.z-a.z*b.y,a.z*b.x-a.x*b.z,a.x*b.y-a.y*b.x)end
vmath.normalize=function(a)local q=math.sqrt(vmath.dot(a,a));return vec(a.x/q,a.y/q,a.z/q)end
gui.pick_node=function(n,x,y)
 return n.enabled and not n.deleted and math.abs(n.position.x-x)<=n.size.x*.5
    and math.abs(n.position.y-y)<=n.size.y*.5
end
local function press()
 local g=geometry(self)
 assert(env.on_input(self,hash("touch"),{pressed=true,x=g.map_end-55,y=g.layer_y}))
 assert(self.scene_dirty);self.scene_dirty=false;return render()
end
local function tick()
 Scene.tick(self,.06)
 if self.scene_dirty then self.scene_dirty=false;render() end
end
for _,w in ipairs({960,1200})do
 width=w;job.cam=Camera.new(job);frame()
 local c=job.cam;local old_yaw,old_pitch,old_zoom=c.yaw,c.pitch,c.zoom
 local p=press()
 assert(c.mode=="down" and Camera.prepared(c)==0 and p.transit_legend.text:find("0/9",1,true))
 assert(self.planet_controls.framing_node.text=="ОТМЕНИТЬ")
 local old_nodes,old_stream=#nodes,c.stream
 local at_start,cleared=commits,clears
 for i=1,100 do
  tick()
  assert(c.blend==0 and self.pixel_paint==p and #nodes==old_nodes)
  assert(p.transit_legend.text:find((commits-at_start).."/9",1,true))
  if Camera.prepared(c)==4 then break end
 end
 assert(Camera.prepared(c)==4)
 local prebakes,prewrites=bakes,writes
 for i=1,3 do tick()end
 assert(c.stream.work and c.zoom==1.64 and bakes==prebakes and writes==prewrites,
     "waiting must not rebake the stopped orbit or rebuild GUI")
 p=press()
 assert(c.mode=="cancel" and old_stream.dead and not old_stream.work and not c.stream)
 assert(clears==cleared+4 and not next(old_stream.slots) and not next(old_stream.grid))
 assert(p.transit_legend.text=="ВОЗВРАТ НА ОРБИТУ")
 local last_zoom=c.zoom
 for i=1,10 do tick();assert(c.zoom<=last_zoom and c.blend==0);last_zoom=c.zoom end
 assert(c.mode=="orbit" and c.yaw==old_yaw and c.pitch==old_pitch and c.zoom==old_zoom)
 assert(self.planet_controls.framing_node.text=="ПРИБЛИЗИТЬ" and E.Save.boundary_stamp(world)==stamp)
 -- A true completed visit and panned return; cancellation cannot erase
 -- its bookmark or reuse a partial grid, nor close a committed descent.
 p=press();local valid=c.stream;at_start=commits
 local count=0
 while not valid.ready do
  tick();count=count+1;assert(count<100)
  if not valid.ready then assert(Camera.prepared(c)==commits-at_start)end
 end
 assert(valid.prepared==9 and commits-at_start==9 and c.fly~=nil and not Camera.prepared(c))
 assert(self.planet_controls.framing_node.text=="СПУСК…")
 press();assert(c.mode=="down" and c.stream==valid and not valid.dead)
 for i=1,55 do tick();if c.mode=="ground" then break end end
 assert(c.mode=="ground" and self.planet_controls.framing_node.text=="НА ОРБИТУ")
 c.wantx,c.wantz=7,-3
 for i=1,25 do tick()end
 assert(c.x>6.9 and c.z< -2.9)
 press();for i=1,56 do tick()end
 local prior=c.return_site;assert(prior and prior.x==c.x and prior.z==c.z and c.mode=="orbit")
 local from_yaw,from_pitch=c.yaw,c.pitch
 p=press();local aborted=c.stream;assert(c.x==prior.x and c.z==prior.z and c.preload_bookmark==prior)
 cleared=clears;press();for i=1,10 do tick()end
 assert(c.return_site==prior and not c.preload_bookmark and aborted.dead and clears==cleared)
 assert(c.yaw==from_yaw and c.pitch==from_pitch and not c.stream)
 press();assert(c.stream~=aborted and c.x==prior.x and c.z==prior.z)
 press();for i=1,10 do tick()end
 assert(c.mode=="orbit" and E.Save.boundary_stamp(world)==stamp)
 print("PASS PRELOAD HUD/CANCEL",w,"0-4/9, no stalled rebakes; 9 commits before descent; panned retry",prior.x,prior.z)
end
Patch.chunk=true_chunk
