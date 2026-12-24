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
 c.mode="up";render();p=self.pixel_paint;assert(p.backdrop and not p.backdrop.rim.enabled)
 pose.zoom=1.18;pose.blend=0;Scene.tick(self,.016);assert(not p.backdrop.rim.enabled and p.backdrop.sky.enabled)
 pose.zoom=1;Scene.tick(self,.016);assert(p.backdrop.rim.enabled and near(p.backdrop.rim.color.w,1))
 Camera.step=oldstep;c.mode="orbit";c.zoom=1;c.blend=0
 frame();assert(uploads==2 and E.Save.boundary_stamp(world)==stamp)
 print("PASS",width,"sky",p.backdrop.sky.size.x,p.backdrop.sky.size.y,"upload names",uploads,"geo",p.x,p.y,p.radius)
end
local n=#textures.eon_starfield.p+#textures.eon_atmospheric_rim.p;assert(n==233472)
print("Same original fallback textures: 233472 RGBA bytes; no additional named slot when re-entering.")
