local Tiles=require "pixel.tiles"
local Observations=require "pixel.observations"
local Migration=require "pixel.migration"
local SpeciesRange=require "pixel.species_range"
local Theme=require "pixel.theme"
local Camera=require "pixel.approach"
local Towns=require "pixel.towns"
local Flight=require "pixel.flight"
local Surface=require "pixel.surface_climate"
local Material=require "pixel.material_field"
local Stream=require "pixel.stream"
local socket=require "socket"
local M={}
local serial=0
local function same_ground(old,c,w,layer,s,serial)
 return old and old.serial==serial and old.stream==s and old.world==w and old.year==w.meta.year
  and old.layer==layer and old.revision==s.revision and old.town_draw==s.town_draw_revision
  and old.season==(w.planet.climate and w.planet.climate.current_season_index)
  and old.bounds==s.bounds_ok and old.x==c.x and old.z==c.z and old.surface_y==c.surface_y
  and old.yaw==c.yaw and old.pitch==c.pitch and old.zoom==c.zoom and old.theme==c.theme
  and old.clock==c.clock and old.aspect==c.aspect and old.lzoom==c.lzoom and old.tilt==c.tilt
  and old.wet==c.air_moisture and old.temp==c.air_temperature
end

local function fitted_radius(full, orbit, zoom)
 -- Only the resting globe needs breathing room. Restore the original
 -- presentation size before the world/ground overlap to keep the close-up.
 return Flight.mix(orbit,full,Flight.ease(((zoom or 1)-1)/.64))
end
-- Reuse the two existing text nodes. No GUI rebuild, new texture, or
-- unchanged orbit bake just to advance one committed tile in the readout.
local function sync_transit(p)
 if not p.transit_legend then return end
 local c=p.cam
 local count=Camera.prepared(c)
 local status=count or c.mode
 local controls=p.transit_controls
 if status==p.transit_status then return end
 p.transit_status=status
 local action,legend
 if count~=nil then action,legend="ОТМЕНИТЬ","ГОТОВИМ ПОВЕРХНОСТЬ  ·  "..count.."/9"
 elseif c.mode=="down" then action,legend="СПУСК…","СПУСК К ПОВЕРХНОСТИ"
 elseif c.mode=="up" or c.mode=="cancel" then action,legend="ВОЗВРАТ…","ВОЗВРАТ НА ОРБИТУ"
 else return end
 gui.set_text(p.transit_legend,legend)
 if controls and controls.framing_node and controls.transit_caption~=action then
  controls.transit_caption=action;gui.set_text(controls.framing_node,action)
 end
end
local function frame_aspect(cam,paint,radius)
 -- Match the available left panel: leave the controls and sidebar intact.
 local max_aspect=math.max(1,math.min(1.46,paint.available_width/(radius*2.24)))
 return Flight.mix(1,max_aspect,Flight.ease(cam.blend))
end
-- Keep the surrounding space separate from the baked scene: no extra
-- render target, material, ray/hit test or geographic change. Retain the
-- previous approved ground image verbatim once the optical descent starts.
local function sync_backdrop(paint)
 local b=paint.backdrop;if not b then return end
 local c=paint.cam
 local z=c.zoom or 1
 local sky=(1-Flight.ease((z-1.10)/.32))*(1-c.blend)
 local rim=(1-Flight.ease((z-1.01)/.13))*(1-c.blend)
 if b.sky and b.sky_on~=sky then
  b.sky_on=sky;gui.set_enabled(b.sky,sky>.002)
  if sky>.002 then gui.set_color(b.sky,vmath.vector4(1,1,1,.76*sky)) end
 end
 if b.rim and b.rim_on~=rim then
  b.rim_on=rim;gui.set_enabled(b.rim,rim>.002)
  if rim>.002 then gui.set_color(b.rim,vmath.vector4(1,1,1,rim)) end
 end
 if b.rim and rim>.002 then
  local extent=paint.radius*2*z*b.rim_scale
  if b.extent~=extent then b.extent=extent;gui.set_size(b.rim,vmath.vector3(extent,extent,0)) end
 end
end
function M.enabled()
 return sys.get_config_int("eon.pixel_globe",0)==1
end
function M.point(self,region)
 local paint=self.pixel_paint
 if not paint or not self.pixel_map_node then return end
 local dx,dy,z=Observations.project(self.world.planet.map,region,paint.yaw,paint.pitch)
 return paint.x+dx*paint.radius,paint.y+dy*paint.radius,z>.055 and paint.cam.mode=="orbit"
end
function M.pick(self,position)
 local paint=self.pixel_paint
 if not paint or not self.pixel_map_node or paint.cam.mode~="orbit" then return end
 -- Hit the marker the player can see, not the nearest sector behind it.
 -- A label is drawn over the pins; inspect targets in the same stacking
 -- order. Overlays with no live badges never register mesh targets.
 local targets=paint.settlement_targets
 if targets then
  for i=#targets,1,-1 do
   local hit=targets[i]
   local dx,dy=position.x-hit.x,position.y-hit.y
   local inside
   if hit.h then inside=math.abs(dx)<=hit.w*.5 and math.abs(dy)<=hit.h*.5
   else inside=dx*dx+dy*dy<=hit.r*hit.r end
   if inside then
    paint.cam.return_site=nil
    return hit.id
   end
  end
 end
 for _,hit in ipairs(paint.wildlife_targets or {})do
  if (position.x-hit.x)^2+(position.y-hit.y)^2<=hit.r*hit.r then
   paint.cam.return_site=nil
   return hit.id
  end
 end
 local px,py=(position.x-paint.x)/paint.radius,(position.y-paint.y)/paint.radius
 if px*px+py*py>1.01 then return end
 if paint.theme then
  local id=Theme.pick(px,py,paint.yaw,paint.pitch)
  if id then paint.cam.return_site=nil end
  return id
 end
 local selected,best=nil,math.huge
 local map=self.world.planet.map
 for _,r in ipairs(map.regions) do
  local x,y,z=Observations.project(map,r,paint.yaw,paint.pitch)
  if z>0 then
   local d=(px-x)^2+(py-y)^2
   if d<best then selected,best=r.id,d end
  end
 end
 if selected then paint.cam.return_site=nil end
 return selected
end
local function request(self,cam,trace)
 local old=cam.raster
 local material=cam.job.material_handle
 local relief=cam.job.relief_handle
 -- During preload the zoom and aim stop moving. Reuse the already baked
 -- orbit: drawing the same 3D sphere needlessly competes with the chunk job.
 if not trace and cam.blend<.001 and old and old.blend<.001 and old.yaw==cam.yaw
      and old.pitch==cam.pitch and old.zoom==cam.zoom and old.theme==cam.theme and old.material==material and old.relief==relief then return end
 local w=self.world
 local stream=cam.stream
 local full=cam.mode=="ground" and cam.blend==1 and stream and stream.ready and not stream.dead
 -- Paused ground may become stationary while the live panel, terrain
 -- prefetch and town display still work. Reuse only the exact last bake:
 -- shader time, view, ground resource revisions and world all must agree.
 if full and not trace and not cam.drag and same_ground(old,cam,w,self.layer,stream,serial) then
  return
 end
 serial=serial+1
 local stamp={yaw=cam.yaw,pitch=cam.pitch,zoom=cam.zoom,blend=cam.blend,theme=cam.theme,material=material,relief=relief}
 if full then
  stamp.serial,stamp.stream,stamp.world,stamp.year,stamp.layer=serial,stream,w,w.meta.year,self.layer
  stamp.revision,stamp.town_draw,stamp.bounds=stream.revision,stream.town_draw_revision,stream.bounds_ok
  stamp.season=w.planet.climate and w.planet.climate.current_season_index
  stamp.x,stamp.z,stamp.surface_y,stamp.clock=cam.x,cam.z,cam.surface_y,cam.clock
  stamp.aspect,stamp.lzoom,stamp.tilt=cam.aspect,cam.lzoom,cam.tilt
  stamp.wet,stamp.temp=cam.air_moisture,cam.air_temperature
 end
 cam.raster=stamp
 local ground_probe
 if full and stream.ctx and stream.ctx.android_ground_probe and self.android_probe and self.paused
     and self.view=="map" and self.layer=="biome" and self.selected_region==59
     and cam.tilt==1 and stream.site_world==w and stream.site_year==w.meta.year
     and stream.town_world==w and stream.town_year==w.meta.year
     and stream.town_revision==stream.revision and stream.bounds_ok then
  local phase=stream.cx==0 and stream.cz==0 and cam.x==0 and cam.z==0 and "center"
     or stream.cx==1 and stream.cz==0 and cam.x>50 and math.abs(cam.z)<5 and "pan"
  local tile=phase and stream.grid[stream.cx..":"..stream.cz]
  local g=tile and tile.facts.android_ground
  local foot=stream.android_ground_foot
  local bed=phase and Stream.height(stream,cam.x,cam.z)
  if phase and g and foot and bed and foot.world==w and foot.year==w.meta.year
     and foot.rooted and foot.modules>0 and foot.points==foot.modules*32 and foot.invalid==0
     and g.corners>0 and g.removed>0 and g.vertices==tile.facts.vertices and g.land>0
     and material and relief and cam.job.android_relief_stamp
     and not (stream.android_ground_sent and stream.android_ground_sent[phase]) then
   local world_stamp=assert(require("scripts.eon").Save.boundary_stamp(w))
   assert(cam.job.android_relief_stamp==world_stamp,"Android ground proof lost paused owner")
   stream.android_ground_sent=stream.android_ground_sent or {}
   stream.android_ground_sent[phase]=true
   ground_probe=phase
   print(("EON ANDROID GROUND READY %s %d %d %d %s %d %d %d %d %d %d %d %d %d %.17g %.17g %.17g %.17g %.17g %.17g %.17g %.17g %.17g %.17g %.17g"):format(
      phase,w.meta.seed,w.meta.year,serial,world_stamp,stream.cx,stream.cz,g.corners,g.removed,g.vertices,g.land,
      foot.modules,foot.points,foot.invalid,foot.max_gap,cam.x,cam.z,cam.lzoom,cam.yaw,cam.pitch,cam.aspect,
      cam.surface_y,bed,material,relief))
  end
 end
 msg.post("@render:","eon_pixel_map_bake",{serial=serial,seed=w.meta.seed,year=w.meta.year,
  yaw=cam.yaw,pitch=cam.pitch,zoom=cam.zoom,x=cam.x,z=cam.z,ground=cam.blend,
  ground_probe=ground_probe,
  safe_ground_bounds=cam.stream and cam.stream.bounds_ok==true or false,
  material=material,relief=relief,proof_layer=cam.job.android_relief_probe and self.layer or nil,aspect=cam.aspect or 1,lzoom=cam.lzoom,tilt=cam.tilt,surface_y=cam.surface_y or 0,clock=cam.clock,wet=cam.air_moisture,temp=cam.air_temperature,trace=trace,theme=cam.theme})
end
local function thematic(self)
 return Theme.supported(self.layer,self.world.planet and self.world.planet.map)
end
local function terrain_layer(self)
 return self.layer=="biome" or self.layer=="migration" or self.layer=="species" or thematic(self)
end
function M.terrain_ground(self)
 local paint=self.pixel_paint
 return self.view=="map" and terrain_layer(self) and paint~=nil and paint.cam.mode=="ground"
end
function M.ground(self)
 return self.layer=="biome" and M.terrain_ground(self)
end
function M.ground_ice(self)
 if not M.ground(self) then return end
 return Towns.ice_blocked(self.pixel_paint.cam,self.world,self.selected_region)
end
function M.focus(self,id,kind)
 if M.enabled() then self.pixel_focus_region,self.pixel_focus_kind=id,kind end
end
function M.toggle(self)
 if not self.pixel_map_node or not self.pixel_paint then return false end
 local cam=self.pixel_paint.cam
 local region=self.world.planet.map.regions[self.selected_region or 0]
 if region then
  local snapshot=cam.mode=="orbit" and Surface.snapshot(self.world,true) or nil
  if Camera.toggle(cam,self.world,region,snapshot) then
   if snapshot then
    local climate=self.world.planet.climate
    cam.stream.site_world,cam.stream.site_year,cam.stream.site_season=
     self.world,self.world.meta.year,climate and climate.current_season_index
   end
   self.scene_dirty=true
  end
 end
 return true
end
function M.input(self,action_id,action)
 local p=self.pixel_paint
 if not p or not self.pixel_map_node or self.scene_dirty or self.view~="map" or not terrain_layer(self) or self.creator_modal then return end
 local c=p.cam
 if c.mode~="ground" or (action_id~=hash("touch") and action_id~=nil) then return end
 if not action.screen_x or not action.screen_y then return end
 local m=gui.screen_to_local(self.pixel_map_node,vmath.vector3(action.screen_x,action.screen_y,0))
 if action.pressed and m.y>p.bottom and m.y<p.top and math.abs(m.x-p.x)<p.radius*1.12*(c.aspect or 1) and math.abs(m.y-p.y)<p.radius*1.12 then
  c.drag={x=m.x,y=m.y};return true
 end
 if c.drag then
  if action.released then c.drag=nil;return true end
  local dx,dy=m.x-c.drag.x,m.y-c.drag.y
  local frac=38/(p.radius*1.12*c.lzoom)
  c.wantx=math.max(-900,math.min(900,c.wantx-dx*frac))
  c.wantz=math.max(-900,math.min(900,c.wantz+dy*frac*1.5))
  c.drag.x,c.drag.y=m.x,m.y
  return true
 end
end
local function show_marker(p)
 local cam=p.cam
 local alpha=cam.mark_opacity or 0
 if alpha<=.02 or not cam.dir then
  if p.marker_on then
   for _,n in ipairs(p.marker) do gui.set_enabled(n,false) end
   p.marker_on=false
  end
  return
 end
 local outline=Flight.sector_outline(cam.dir,cam.job.world.planet.map,cam.yaw,cam.pitch,cam.zoom)
 local wh=p.radius*2.24
 local back=vmath.vector4(.04,.10,.13,.8*alpha)
 local ink=vmath.vector4(1,.79,.38,alpha)
 local count=#p.marker/2
 for i=1,count do
  local a,b=outline and outline[i],outline and outline[i%#outline+1]
  local visible=false
  -- Paint all shadow segments below the face of the whole contour.
  local shadow,stroke=p.marker[i],p.marker[count+i]
  if a and a.depth>.05 and b.depth>.05 then
   local ax,ay=p.x+a.x*wh,p.y+a.y*wh
   local bx,by=p.x+b.x*wh,p.y+b.y*wh
   local dx,dy=bx-ax,by-ay
   local length=math.sqrt(dx*dx+dy*dy)
   -- The line is a GUI overlay. Keep it out of the header, side panel
   -- and controls even if a sector is selected near the limb.
   visible=length>.22 and math.min(ax,bx)>=p.left and math.max(ax,bx)<=p.right
    and math.min(ay,by)>=p.bottom and math.max(ay,by)<=p.top
   if visible then
    local center=vmath.vector3((ax+bx)*.5,(ay+by)*.5,0)
    local angle=vmath.quat_rotation_z(math.atan2(dy,dx))
    gui.set_position(shadow,center);gui.set_rotation(shadow,angle)
    gui.set_position(stroke,center);gui.set_rotation(stroke,angle)
    gui.set_size(shadow,vmath.vector3(length+2.5,3.8,0));gui.set_color(shadow,back)
    gui.set_size(stroke,vmath.vector3(length+1.6,1.8,0));gui.set_color(stroke,ink)
   end
  end
  gui.set_enabled(shadow,visible);gui.set_enabled(stroke,visible)
 end
 p.marker_on=true
end
local function build_task(job,quick,legacy)
 return coroutine.create(function()
  return Tiles.generate(job.seed,job.snapshot,quick,not quick and job.facts or nil,legacy)
 end)
end
local function install(self,job,data,facts,preview)
 local began=self.android_probe and socket.gettime()
 local ok,err=pcall(resource.set_buffer,hash("/pixel/dummy.bufferc"),data)
 if not ok then return false,err end
 local upload_ms=began and (socket.gettime()-began)*1000
 job.data,job.facts=data,facts
 if not job.cam then job.cam=Camera.new(job) end
 if self.android_probe then
  print(("EON PIXEL MAP %s seed=%d y%d tiles=%d ms=%.1f vertices=%d upload_ms=%.2f"):format(preview and "PREVIEW" or "DETAIL",
   job.seed,job.world.meta.year,facts.tile_count,(socket.gettime()-job.started)*1000,facts.vertices,upload_ms))
  if facts.coast_profile then
   local c=facts.coast_profile
   print(("EON PIXEL COAST cells=%d samples=%d sample_ms=%.2f clip_ms=%.2f emit_ms=%.2f"):format(
      c.cells,c.samples,c.sample_ms,c.clip_ms,c.emit_ms))
  end
 end
 request(self,job.cam,not preview)
 self.scene_dirty=true
 return true
end
local function failed(s,why)
 if not s.preview and not s.legacy then
  s.legacy=true
  s.task=build_task(s,false,true)
  print("EON PIXEL COAST RETAIN BASE "..tostring(why))
 elseif s.cam then
  s.done=true;print("EON PIXEL MAP DETAIL RETAIN PREVIEW "..tostring(why))
 else
  s.failed=true;print("EON PIXEL MAP FALLBACK "..tostring(why))
 end
end
-- Keep a single dynamic texture for this collection. It is not published
-- to the renderer until the full same-owner image upload has succeeded.
local function texture_upload(self,member,path,data)
 local format=graphics.TEXTURE_FORMAT_RGBA
 local params={width=Material.WIDTH,height=Material.HEIGHT,type=graphics.TEXTURE_TYPE_2D,format=format}
 if not self[member] then self[member]=resource.create_texture(path,params) end
 resource.set_texture(self[member],{width=params.width,height=params.height,
  x=0,y=0,type=params.type,format=format,mipmap=0},data)
 return assert(resource.get_texture_info(self[member]).handle)
end
local function material_upload(self,data,normals)
 if not normals then
  return texture_upload(self,"pixel_material_resource","/eon_geographic_material.texturec",data)
 end
 -- The existing field-only texture may still be bound by this owner.
 -- Never overwrite it while preparing the optional dual material. The
 -- normal goes first; a failed or partially-written dual albedo remains
 -- unpublished, leaving the previously baked field intact.
 local relief=texture_upload(self,"pixel_relief_resource","/eon_geographic_relief.texturec",normals)
 local handle=texture_upload(self,"pixel_dual_material_resource","/eon_geographic_relief_albedo.texturec",data)
 assert(handle~=relief)
 return handle,relief
end
local function material_tick(self,s)
 if sys.get_config_int("eon.experimental_material_field",0)~=1 then return end
 if not s or not s.done or s.failed or s.legacy or s.material_done
       or s.world~=self.world or self.scene_dirty or not self.paused
       or self.view~="map" or not terrain_layer(self) or not s.cam
       or s.cam.mode~="orbit" or s.cam.drag then return end
 -- Android Pixel CI only: the existing ordinary r59 selection captures
 -- the mesh first, then its Migration tap arms the same paused owner.
 -- Ordinary runs and the Linux triple never execute this diagnostic gate.
 local probe=self.android_probe and s.seed==87867631 and sys.get_config_int("eon.android_relief_probe",0)==1
 if probe then
  if not s.android_relief_probe then
   if self.layer~="biome" or self.selected_region~=59 or s.cam.theme or s.cam.blend~=0 then return end
   s.android_relief_probe=true;s.android_relief_layer=self.layer
   s.android_relief_stamp=assert(require("scripts.eon").Save.boundary_stamp(self.world))
   request(self,s.cam,true)
   print(("EON ANDROID RELIEF BASE %d %d %d %s"):format(s.seed,self.world.meta.year,serial,s.android_relief_stamp))
   return
  end
  if not s.android_relief_armed then
   if self.layer~="migration" then return end
   s.android_relief_armed=true
   print(("EON ANDROID RELIEF ARM %d %d %s"):format(s.seed,self.world.meta.year,s.android_relief_stamp))
  end
 end
 local work=s.material_work
 if not work then work=Material.new(s,sys.get_config_int("eon.experimental_relief_field",0)==1);s.material_work=work end
 local step_started=probe and socket.gettime()
 local result,data,normals=Material.step(work,s,socket.gettime,probe and s.android_relief_armed)
 if probe then
  local dt=(socket.gettime()-step_started)*1000
  work.probe_steps=(work.probe_steps or 0)+1
  work.probe_total=(work.probe_total or 0)+dt
  work.probe_max=math.max(work.probe_max or 0,dt)
  if result=="pending" and work.probe_steps%128==0 then
   print(("EON ANDROID RELIEF PROGRESS %d %d %d %d %.3f %.3f"):format(
    s.seed,self.world.meta.year,work.probe_steps,work.probe_resumes,work.probe_total,work.probe_max))
  end
 end
 if result=="pending" then return end
 s.material_work=nil;s.material_done=true
 if result~="ready" or self.pixel_job~=s or s.world~=self.world then
  if probe then print("EON ANDROID RELIEF FAIL "..tostring(result)) end
  return
 end
 if probe then
  assert(normals and require("scripts.eon").Save.boundary_stamp(self.world)==s.android_relief_stamp,
   "Android material proof lost its exact paused owner")
 end
 local t=socket.gettime()
 local ok,handle,relief=pcall(material_upload,self,data,normals)
 if not ok then
  print("EON MATERIAL SOURCE FALLBACK "..tostring(handle));return
 end
 s.material_handle,s.relief_handle=handle,relief
 if self.android_probe then
  print(("EON MATERIAL FIELD seed=%d upload_ms=%.2f"):format(s.seed,(socket.gettime()-t)*1000))
 end
 if probe then
  local m=resource.get_texture_info(self.pixel_dual_material_resource)
  local n=resource.get_texture_info(self.pixel_relief_resource)
  local mh,nh=resource.get_texture_info(m.handle),resource.get_texture_info(n.handle)
  assert(m.handle==handle and n.handle==relief and handle~=relief and mh.handle==handle and nh.handle==relief)
  -- request(trace=true) immediately below reserves the next serial. The
  -- verifier accepts it only after that actual render and presentation.
  print(("EON ANDROID RELIEF UPLOAD %d %d %d %s %.17g %.17g %d %d %d %d %d %d %d %.3f %.3f %.3f"):format(
   s.seed,self.world.meta.year,serial+1,s.android_relief_stamp,handle,relief,m.width,m.height,m.mipmaps,n.width,n.height,n.mipmaps,
   work.probe_steps,work.probe_total,work.probe_max,(socket.gettime()-t)*1000))
 end
 request(self,s.cam,true)
end
function M.tick(self,dt)
 local s=self.pixel_job
 if s and s.world==self.world and not s.failed and not s.done then
  local deadline=socket.gettime()+.0045
  repeat
   local ok,data,facts=coroutine.resume(s.task)
   if not ok then failed(s,data);break end
   if coroutine.status(s.task)=="dead" then
    local installed,why=install(self,s,data,facts,s.preview)
    if not installed then failed(s,why);break end
    if s.preview then
     s.preview=false
     s.task=build_task(s,false)
     break
    end
    s.done=true
   end
  until s.done or socket.gettime()>=deadline
 end
 material_tick(self,s)
 local paint=self.pixel_paint
 if not paint or self.scene_dirty or self.view~="map" or not terrain_layer(self) or paint.cam.job.world~=self.world then return end
 local moved,changed=Camera.step(paint.cam,dt,self.paused)
 if paint.cam.mode=="down" or paint.cam.mode=="ground" then Towns.step(paint.cam,self.world) end
 if moved then
  local radius=fitted_radius(paint.full_radius,paint.orbit_radius,paint.cam.zoom)
  local aspect=frame_aspect(paint.cam,paint,radius)
  if paint.radius~=radius or paint.cam.aspect~=aspect then
   paint.radius=radius
   paint.cam.aspect=aspect
   gui.set_size(self.pixel_map_node,vmath.vector3(radius*2.24*aspect,radius*2.24,0))
  end
  sync_backdrop(paint);sync_transit(paint)
  request(self,paint.cam,false);show_marker(paint)
 end
 local ice=M.ground_ice(self)
 if changed or paint.cam.readout_ice~=ice then self.scene_dirty=true end
 paint.cam.readout_ice=ice
end
function M.draw(self,g,a)
 self.pixel_map_node=nil;self.pixel_paint=nil
 if not M.enabled() or self.view~="map" or not terrain_layer(self) then return false end
 local w=self.world
 if not self.pixel_job or self.pixel_job.world~=w then
  local snapshot=Surface.snapshot(w,false)
  local old=self.pixel_job
  local job={world=w,snapshot=snapshot,seed=w.meta.seed,started=socket.gettime(),
   preview=not old or old.seed~=w.meta.seed}
  job.task=build_task(job,job.preview)
  self.pixel_job=job
 end
 local job=self.pixel_job
 if job.failed or not job.cam then return false end
 local cam=job.cam
 local overlay=thematic(self)
 local previous_theme=cam.theme
 cam.theme=overlay and a.theme() or nil
 local region=w.planet.map.regions[self.pixel_focus_region or 0]
 if region then
  local kind=self.pixel_focus_kind or "CHAPTER"
  self.pixel_focus_region,self.pixel_focus_kind=nil,nil
  Camera.focus(cam,w,region)
  request(self,cam,true)
  if self.android_probe then
   print(("EON PIXEL %s FOCUS sector=%d lat=%.3f lon=%.3f"):format(kind,region.id,cam.pitch*180/math.pi,cam.yaw*180/math.pi))
  end
 end
 local x,y=g.map_left+g.grid_width*.5,g.map_bottom+g.grid_height*.5
 local full_radius=g.planet_diameter*.5
 -- Keep the orbit clear of the header and the row of bottom controls.
 -- map_near_top reserves the header; the buttons extend 16 above layer_y.
 local lower=math.max(g.map_near_bottom,g.layer_y+16)
 local orbit_radius=math.min(full_radius,math.max(1,math.min(g.map_near_top-y,y-lower)-8))
 local radius=fitted_radius(full_radius,orbit_radius,cam.zoom)
 -- Let the terrain meet the tools and the region card instead of floating
 -- between two empty rails. The width cap still matches the render target.
 local available=2*math.min(x-g.margin-17,g.map_end+12-x)
 local previous_aspect=cam.aspect or 1
 cam.aspect=frame_aspect(cam,{available_width=available},radius)
 local proof_layer_changed=job.android_relief_probe and job.android_relief_layer~=self.layer
 if proof_layer_changed then job.android_relief_layer=self.layer end
 if previous_aspect~=cam.aspect or previous_theme~=cam.theme or proof_layer_changed then
  request(self,cam,previous_theme~=cam.theme or proof_layer_changed)
 end
 local backdrop=a.backdrop and cam.mode~="ground" and a.backdrop(self,g,x,y,radius)
 local node=gui.new_box_node(vmath.vector3(x,y,0),vmath.vector3(radius*2.24*cam.aspect,radius*2.24,0))
 gui.set_material(node,"pixel_present")
 gui.set_color(node,vmath.vector4(1,1,1,1))
 self.nodes[#self.nodes+1]=node
 self.map_position_node=node;self.pixel_map_node=node
 local map=w.planet.map
 local paint={cam=cam,x=x,y=y,radius=radius,available_width=available,full_radius=full_radius,orbit_radius=orbit_radius,yaw=cam.yaw,pitch=cam.pitch,marker={},bottom=g.map_near_bottom,top=g.map_near_top}
 paint.left,paint.right=g.map_left+3,g.map_end-3
 for i=1,Flight.OUTLINE_STEPS*8 do
  local edge=gui.new_box_node(vmath.vector3(),vmath.vector3(1,1,0))
  gui.set_enabled(edge,false);self.nodes[#self.nodes+1]=edge;paint.marker[i]=edge
 end
 paint.theme=overlay
 self.pixel_paint=paint;paint.backdrop=backdrop
 sync_backdrop(paint)
 if cam.mode~="orbit" then
  local legend=cam.mode=="ground" and "ПОВЕРХНОСТЬ  ·  СЕКТОР "..self.selected_region or "ВЫБРАННЫЙ УЧАСТОК"
  if self.layer=="migration" then legend="ПОТОКИ ВИДНЫ С ОРБИТЫ" end
  if self.layer=="species" then legend="АРЕАЛ ВИДЕН С ОРБИТЫ" end
  if overlay then legend="ВЫБРАННЫЙ СЛОЙ ВИДЕН С ОРБИТЫ" end
  paint.transit_legend,paint.transit_controls=a.modes(self,g,legend)
  sync_transit(paint)
  show_marker(paint);return true
 end
 local function point(id)
  local dx,dy,z=Observations.project(map,map.regions[id],cam.yaw,cam.pitch)
  if z>.055 then return x+dx*radius,y+dy*radius end
 end
 local V=vmath.vector4
 local gold=V(.99,.74,.34,1)
 local selected=w.planet.map.regions[self.selected_region or 0]
 if selected then
  local sx,sy=point(selected.id)
  if sx then a.pie(self,sx,sy,15,15,V(.92,.9,.72,.44)) end
 end
 if self.layer=="species" then
  local legend
  if a.archival_delivery or self.history_visit and not self.history_visit_species then
   legend="МЕСТА ИЗ ЗАПИСИ"
  else
   legend=SpeciesRange.draw(self,paint,a,a.species)
   if self.history_visit_species then legend="СЕЙЧАС: "..legend end
  end
  a.modes(self,g,legend)
  return true
 end
 if self.layer=="migration" then
  -- Never present today's animal flows as arrows for an archival delivery.
  local legend=(a.archival_delivery or self.history_visit) and "МЕСТА ИЗ ЗАПИСИ"
     or Migration.draw(self,paint,a,a.species and a.species.id)
  a.modes(self,g,legend)
  return true
 end
 if overlay then
  -- Same historical locator and selected region. Do not mix town pins
  -- with trade routes, or use one pin per historical town in a shared sector.
  local drawn={}
  for _,town in ipairs(w.civilization.settlements or {}) do
   local id=town.region_id
   if town.population>0 and map.regions[id] and not drawn[id] then
    drawn[id]=true
    local sx,sy=point(id)
    if sx then
     a.pie(self,sx,sy,9,9,V(.027,.053,.085,.90))
     a.pie(self,sx,sy,6,6,gold)
    end
   end
  end
  a.modes(self,g)
  return true
 end
 local towns,routes=Observations.live(w)
 -- A receipt visit still shows today's real settlements. Today's trade
 -- arrows would be easy to mistake for the older shipment on its sidebar.
 if a.archival_delivery then routes={} end
 local cyan=V(.37,.95,1,1)
 local visible=false
 for _,r in ipairs(routes) do
  local ax,ay=point(r.from)
  local bx,by=point(r.to)
  if ax and bx and (ax-bx)^2+(ay-by)^2>24^2 then
   local dx,dy=bx-ax,by-ay
   local ln=math.sqrt(dx*dx+dy*dy)
   -- Two lanes with a canonical axis even when the directions are reversed.
   local food=r.resource=="food"
   local offset=(food and -4 or 4)*(r.from<r.to and 1 or -1)/ln
   ax,bx=ax-dy*offset,bx-dy*offset
   ay,by=ay+dx*offset,by+dx*offset
   local ink=food and gold or cyan
   local line=a.box(self,(ax+bx)*.5,(ay+by)*.5,ln,2,ink)
   local angle=vmath.vector3(0,0,math.atan2(dy,dx)*180/math.pi)
   gui.set_rotation(line,angle)
   -- Completed debits, not moving cargo. Remain readable between turns.
   local arrow=gui.new_text_node(vmath.vector3((ax+bx)*.5,(ay+by)*.5,0),"▶")
   gui.set_font(arrow,"planet")
   gui.set_scale(arrow,vmath.vector3(.46,.46,1))
   gui.set_rotation(arrow,angle)
   gui.set_color(arrow,ink)
   self.nodes[#self.nodes+1]=arrow
   visible=true
   if self.android_probe then
    print(("EON PIXEL LIVE ROUTE seed=%d year=%d from=%d to=%d %s=%.6f"):format(w.meta.seed,r.year,r.from,r.to,r.resource,r.amount))
   end
  end
 end
 -- The line is a relation between two projected settlement pins, not a
 -- navigable path. Keep a single local mark in a separate, undirected lane.
 local permit
 local rights=not a.archival_delivery and Observations.unused_passages(w,selected and selected.id,towns) or {}
 for _,p in ipairs(rights) do
  local ax,ay=point(p.from)
  local bx,by=point(p.to)
  if ax and bx then
   local dx,dy=bx-ax,by-ay
   local len=math.sqrt(dx*dx+dy*dy)
   if len>29 then
    local offset=(p.from<p.to and 11 or -11)/len
    ax,ay=ax-dy*offset,ay+dx*offset
    local ink=V(.83,.72,1,.95)
    local angle=vmath.vector3(0,0,math.atan2(dy,dx)*180/math.pi)
    local span=math.min(8,(len-18)/6)
    for i=-1,1 do
     local t=.5+i*span*1.65/len
     local mx,my=ax+dx*t,ay+dy*t
     local back=a.box(self,mx,my,span+1.5,4,V(.055,.058,.094,.92))
     local dash=a.box(self,mx,my,span,1.8,ink)
     gui.set_rotation(back,angle);gui.set_rotation(dash,angle)
    end
    permit=p.mode
    if self.android_probe then
     print(("EON PIXEL UNUSED RIGHT seed=%d year=%d ends=%d/%d mode=%s"):format(w.meta.seed,w.meta.year,p.from,p.to,p.mode))
    end
    break
   end
  end
 end
 require("pixel.civic_overlay").draw(self,g,a,paint,towns,routes,point,selected)
 -- Restore the actual living-world medallions lost when the authoritative
 -- 3D globe replaced the older flat-map presentation. Keep today's wildlife
 -- separate from historical receipts, thematic colours and visible routes.
 local wildlife=0
 if job.done and not self.history_visit and not a.archival_delivery and not permit and not visible then
  wildlife=require("pixel.wildlife_overlay").draw(self,g,a,paint,towns,selected)
 end
 local legend
 if permit then
  legend=permit=="materials" and "ПУНКТИР: ПРАВО НА ПОСТАВКУ" or "ПУНКТИР: ДОСТУП К ШКОЛЕ"
  if visible then legend=legend.."   ·   СТРЕЛКА: ФАКТ ПОСТАВКИ" end
 else
  legend=visible and "ПОСТАВКИ ЗА ГОД  ·  ВЫБЕРИТЕ ПОСЕЛЕНИЕ"
   or not job.done and "КАРТА УТОЧНЯЕТСЯ  ·  МОЖНО ВЫБРАТЬ ПОСЕЛЕНИЕ" or wildlife>0 and "ПОСЕЛЕНИЯ  ·  ДИКИЕ ЖИВОТНЫЕ" or "ПОСЕЛЕНИЯ  ·  ЖИВАЯ КАРТА"
 end
 a.modes(self,g,legend)
 return true
end
return M
