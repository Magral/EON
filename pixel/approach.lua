local Flight=require "pixel.flight"
local Patch=require "pixel.patch"
local Stream=require "pixel.stream"
local Observe=require "pixel.observations"
local Surface=require "pixel.surface_climate"
local Civic=require "scripts.civic_illustration"
local Civilization=require "scripts.civilization"
local M={}
local smooth,mix,optical=Flight.ease,Flight.mix,Flight.optical
local MATCH_DOWN,MATCH_UP,CLOSE_ZOOM=9.80,13.80,1.52
-- Only a small confirmed inhabited steppe site earns the closer visit.
-- Keep ordinary empty-land and other habitat framing unchanged, together
-- with the exact panned return site.
local function close_zoom(world,region)
 if region.biome=="grassland" and world.civilization and world.civilization.founding_families_version==1 then
  local t,s=Civilization.region(world,region.id)
  if t and s and t.population>0 and t.population<=45 and
       s.technology and s.technology.era==0 and Civic.nornik_settlement_ratio(world,region,t,s) then
    return 2.45
  end
 end
 return CLOSE_ZOOM
end
local function wrap(delta)return (delta+math.pi)%(2*math.pi)-math.pi end
local function set_direction(a,d)
 local target=math.atan2(d.x,d.z)
 a.target_yaw=a.yaw+wrap(target-a.yaw)
 a.target_pitch=math.asin(math.max(-.9998,math.min(.9998,d.y)))
 a.dir=d
end
function M.new(job)
 return {job=job, yaw=job.facts.yaw,pitch=job.facts.pitch,zoom=1,blend=0,tilt=1,lzoom=1,x=0,z=0,
     wantx=0,wantz=0,clock=0,mode="orbit"}
end
-- An explicit link from a historical chapter is a new destination,
-- unlike an ordinary ascent, which must keep the panned coordinates.
function M.focus(a,world,region)
 a.return_site,a.preload_bookmark=nil,nil
 local x,y,z=Observe.xyz(world.planet.map,region)
 set_direction(a,vmath.vector3(x,y,z))
 if a.stream then Stream.clear(a.stream) end
 a.stream,a.drag,a.fly,a.logged_down,a.logged_up=nil,nil,nil,nil,nil
 a.yaw,a.pitch,a.zoom,a.blend,a.mode=a.target_yaw,a.target_pitch,1,0,"orbit"
 a.x,a.z,a.wantx,a.wantz,a.surface_y=0,0,0,0,0
 a.mark_opacity=0
end
-- UI progress counts committed centre-ring tiles, never estimates wall time.
-- Once the ring is ready or blending has started this is no longer a cancel.
function M.prepared(a)
 if a and a.mode=="down" and not a.fly and a.blend==0 and a.stream
    and not a.stream.ready and not a.stream.dead then return a.stream.prepared or 0 end
end
function M.toggle(a,world,region,snapshot)
 if a.mode=="orbit" then
  local x,y,z=Observe.xyz(world.planet.map,region)
  local anchor=vmath.vector3(x,y,z)
  local visit=a.return_site
  a.return_site,a.preload_bookmark=nil,nil
  local px,pz=0,0
  a.close_zoom=close_zoom(world,region)
  if visit and visit.world==world and visit.region==region.id then
   a.preload_bookmark=visit
   anchor,px,pz=visit.anchor,visit.x,visit.z
   a.close_zoom=visit.close_zoom or a.close_zoom
  end
  local ctx=Patch.context(world.meta.seed,anchor,snapshot or a.job.snapshot)
  -- Only the existing internal Pixel diagnostic visits this opt-in ground.
  -- Ordinary config, other regions and the Linux proof remain independent.
  if sys.get_config_int("eon.android_probe",0)==1
     and sys.get_config_int("eon.android_continuous_ground_probe",0)==1
     and sys.get_engine_info().is_debug and world.meta.seed==87867631 and region.id==59 then
   ctx.continuous_ground=true
   ctx.android_ground_probe=true
  end
  local aim=(px~=0 or pz~=0) and Patch.direction(ctx,px,pz) or anchor
  x,y,z=aim.x,aim.y,aim.z
  set_direction(a,aim)
  if a.stream then Stream.clear(a.stream) end
  a.stream=Stream.new(ctx,px,pz)
  local h,wet,t,_,p,_,_,ridge,_,_,annual=a.stream.ctx.sample(x,y,z)
  a.air_moisture,a.air_temperature=wet,t
  if sys.get_config_int("eon.pixel_climate_probe",0)==1 then
   print(("EON PIXEL SURFACE SEASON year=%d season=%s"):format(world.meta.year,
      tostring(world.planet.climate.current_season_index)))
   local r=region
   print(("EON PIXEL CLIMATE ORBIT seed=%d year=%d sector=%d biome=%s h=%.3f mean=%.3f local=%.3f wet=%.3f cover=%.3f"):format(
      world.meta.seed,world.meta.year,r.id,r.biome,h,annual,t,wet,Surface.cover(h,wet,t,annual,p,ridge)))
  end
  a.x,a.z,a.wantx,a.wantz=px,pz,px,pz
  a.surface_y=0
  a.t,a.fly=0,nil
  a.from_yaw,a.from_pitch,a.from_zoom=a.yaw,a.pitch,a.zoom
  a.mode="down"
  a.mark_opacity=1
  print(("EON PIXEL APPROACH seed=%d year=%d sector=%d lat=%.3f lon=%.3f"):format(
      world.meta.seed,world.meta.year,region.id,a.target_pitch*180/math.pi,a.target_yaw*180/math.pi))
  return true
 elseif M.prepared(a)~=nil then
  if not Stream.abandon_preload(a.stream) then return false end
  -- A second visit may have started from a genuinely panned bookmark.
  -- Cancel to the *original* pose and retain that bookmark for retry.
  a.stream,a.return_site,a.preload_bookmark=nil,a.preload_bookmark,nil
  a.cancel_yaw,a.cancel_pitch,a.cancel_zoom=a.yaw,a.pitch,a.zoom
  a.t,a.fly,a.mark_opacity,a.mode=0,nil,0,"cancel"
  return true
 elseif a.mode=="ground" then
  local aim=Patch.direction(a.stream.ctx,a.x,a.z)
  a.return_site={world=world,region=region.id,anchor=a.stream.ctx.dir,x=a.x,z=a.z,close_zoom=a.close_zoom}
  set_direction(a,aim)
  a.yaw,a.pitch,a.zoom=a.target_yaw,a.target_pitch,MATCH_UP
  a.t=0;a.mode="up";a.drag=nil
  print(("EON PIXEL ASCEND lat=%.3f lon=%.3f x=%.1f z=%.1f"):format(a.pitch*180/math.pi,a.yaw*180/math.pi,a.x,a.z))
  return true
 end
 return false
end
function M.step(a,dt,paused)
 dt=math.min(dt,.065)
 if not paused then a.clock=a.clock+dt end
 if a.mode=="down" then
  if not a.stream.ready then Stream.step(a.stream) end
  a.t=a.t+dt
  local ease=smooth(a.t/.72)
  a.yaw=mix(a.from_yaw,a.target_yaw,ease)
  a.pitch=mix(a.from_pitch,a.target_pitch,ease)
  if not a.fly then
   a.zoom=optical(a.from_zoom,1.64,a.t/.90)
   a.mark_opacity=1-smooth((a.t-.65)/.40)
   if a.stream.ready and a.t>=.95 then
    if sys.get_config_int("eon.pixel_climate_probe",0)==1 then
     local f=a.stream.grid[a.stream.cx..":"..a.stream.cz].facts
     print(("EON PIXEL CLIMATE GROUND h=%.3f cover=%.3f"):format(f.h,f.cover))
    end
    a.surface_y=Stream.height(a.stream,a.x,a.z) or 0
    a.fly,a.preload_bookmark=0,nil
   end
  else
   a.fly=a.fly+dt
   local f=a.fly
   if f<1.38 then
    a.zoom=optical(1.64,MATCH_DOWN,f/1.38)
    a.lzoom=Flight.local_zoom(a.zoom)
    a.blend=smooth((a.zoom-7.35)/(MATCH_DOWN-7.35))
    a.tilt=0;a.mark_opacity=0
    if a.blend>.35 and not a.logged_down then
     a.logged_down=true
     print(("EON PIXEL OVERLAP orbit=%.3f near=%.3f"):format(a.zoom,a.lzoom))
    end
   else
    a.blend=1
    a.tilt=smooth((f-1.58)/1.00)
    a.lzoom=optical(Flight.local_zoom(MATCH_DOWN),a.close_zoom or CLOSE_ZOOM,(f-1.38)/1.20)
    if f>=2.58 then
     a.mode="ground";a.logged_down=nil
     print(("EON PIXEL GROUND lift=%.3f"):format(a.surface_y or 0))
     return true,true
    end
   end
  end
 elseif a.mode=="ground" then
  Stream.step(a.stream)
  a.x,a.z=Stream.follow(a.stream,a.wantx,a.wantz,dt)
  local height=Stream.height(a.stream,a.x,a.z)
  if height then a.surface_y=mix(a.surface_y or height,height,1-math.exp(-7*dt)) end
  a.zoom=MATCH_UP
 elseif a.mode=="cancel" then
  a.t=a.t+dt
  local t=a.t/.56
  if t>=1 then
   a.yaw,a.pitch,a.zoom,a.mode=a.from_yaw,a.from_pitch,a.from_zoom,"orbit"
   return true,true
  end
  a.yaw=mix(a.cancel_yaw,a.from_yaw,smooth(t))
  a.pitch=mix(a.cancel_pitch,a.from_pitch,smooth(t))
  a.zoom=optical(a.cancel_zoom,a.from_zoom,t)
 elseif a.mode=="up" then
  a.t=a.t+dt
  local t=a.t
  if t<1.02 then
   a.tilt=1-smooth(t/1.02)
   a.lzoom=optical(a.close_zoom or CLOSE_ZOOM,Flight.local_zoom(MATCH_UP),t/1.02)
   a.blend=1
  elseif t<1.40 then
   a.tilt=0;a.blend=1-smooth((t-1.02)/.38)
   a.lzoom=Flight.local_zoom(MATCH_UP)
  else
   a.blend=0
   a.zoom=optical(MATCH_UP,1,(t-1.4)/1.50)
   a.mark_opacity=smooth((t-2.2)/.26)*(1-smooth((t-2.92)/.40))
   if t>=2.44 and not a.logged_up then a.logged_up=true;print("EON PIXEL RETURN OUTLINE") end
   if t>=3.32 then
    a.mode="orbit";a.mark_opacity=0;a.logged_up=nil
    print(("EON PIXEL ORBIT lat=%.3f lon=%.3f"):format(a.pitch*180/math.pi,a.yaw*180/math.pi))
    if a.stream and a.stream.ctx and a.stream.ctx.android_ground_probe then
     local w=a.job.world
     assert(a.return_site and a.return_site.world==w and a.return_site.region==59)
     print(("EON ANDROID GROUND RETURN %d %d %s %.17g %.17g %.17g %.17g %.17g %.17g"):format(
      w.meta.seed,w.meta.year,require("scripts.eon").Save.boundary_stamp(w),a.return_site.x,a.return_site.z,
      a.yaw,a.pitch,a.job.material_handle,a.job.relief_handle))
    end
    return true,true
   end
  end
 else return false end
 return true,false
end
return M
