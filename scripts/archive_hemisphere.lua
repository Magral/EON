-- Archive portrait of this exact saved annual map. No simulation or world regeneration.
local Tiles=require "pixel.tiles"
local Pigment=require "pixel.material_palette"
local M={}
local pi,sin,cos,sqrt,asin,atan2=math.pi,math.sin,math.cos,math.sqrt,math.asin,math.atan2
local function clamp(v,a,b)return math.max(a,math.min(b,v))end
local function byte(v)return math.floor(clamp(v,0,1)*255+.5)end
local function finite(v)return type(v)=="number" and v==v and math.abs(v)<math.huge end
local function unit(v)return finite(v) and v>=0 and v<=1 end
-- This input comes from WorldSlots' full saved current map, not an event record.
function M.snapshot(entry)
 local p=entry and entry.preview;local rs=p and p.regions;local profile=p and p.profile
 if not p or p.portrait_source~="world_current_map" or p.portrait_year~=entry.year
  or type(rs)~="table" or #rs~=128 or type(profile)~="table" or profile.version~=1
  or not unit(profile.insolation) or not unit(profile.greenhouse_strength)
  or not unit(profile.water_inventory) or not unit(profile.geological_activity) or not unit(profile.atmosphere_density)
  or not finite(entry.seed) or entry.seed%1~=0 or entry.seed<1 or entry.seed>2147483645
  or not finite(entry.year) or entry.year%1~=0 or entry.year<0 then return end
 local snapshot={planet={profile={insolation=profile.insolation,greenhouse_strength=profile.greenhouse_strength},climate={},map={width=16,height=8,regions={}}}}
 local key={"hemisphere-v1",string.format("%.17g:%.17g:%.17g:%.17g:%.17g",profile.insolation,profile.greenhouse_strength,
  profile.water_inventory,profile.geological_activity,profile.atmosphere_density)}
 for i=1,128 do
  local r=rs[i]
  if type(r)~="table" or r.id~=i or r.x~=(i-1)%16+1 or r.y~=math.floor((i-1)/16)+1 or type(r.biome)~="string" then return end
  local h,level,t,m=r.elevation,r.ocean_threshold,r.climate_mean_temperature,r.climate_mean_moisture
  if not unit(h) or not unit(level) or not unit(t) or not unit(m) or level<=0 or level>=1 then return end
  if (h<level)~=(r.biome=="ocean") then return end
  snapshot.planet.map.regions[i]={temperature=t,moisture=m,elevation=h,ocean_threshold=level,climate_mean_temperature=t}
  key[#key+1]=string.format("%.17g:%.17g:%.17g:%.17g",h,level,t,m)
 end
 return snapshot,table.concat(key,";")
end
local function point(lon,lat)
 local c=cos(lat);return sin(lon)*c,sin(lat),cos(lon)*c
end
local DL,DP=2*pi/1024,pi/512
function M.raster(seed,snapshot,size,checkpoint,pose)
 assert(size>=1 and size<=400 and size%1==0)
 local yaw,pitch
 if pose then yaw,pitch=pose.yaw,pose.pitch
 else yaw,pitch=Tiles.portrait_pose(seed,snapshot,checkpoint) end
 local read,color=Tiles.relief_material_sampler(seed,snapshot)
 local signed_height=Tiles.portrait_height_sampler(seed,snapshot)
 local sy,cy,sp,cp=sin(yaw),cos(yaw),sin(pitch),cos(pitch)
 -- Coordinates and illumination mirror ordinary Pixel orbit. No camera state is changed.
 local sunx,suny,sunz=-.84,.97*cp,.68+.97*sp
 local sl=sqrt(sunx*sunx+suny*suny+sunz*sunz)
 sunx,suny,sunz=sunx/sl,suny/sl,sunz/sl
 local out,blank={},string.char(0,0,0,0)
 local function height(lon,lat)
  return signed_height(point(lon,clamp(lat,-pi/2,pi/2)))
 end
 local at=0
 for py=0,size-1 do
  local y=(py+.5)*2/size-1
  for px=0,size-1 do
   local x=(px+.5)*2/size-1
   local e=1-x*x-y*y
   at=at+1
   if e<=0 then out[at]=blank else
    local z=sqrt(e)
    local xx,yy,zz=x*cy-y*sy*sp+z*sy*cp,y*cp+z*sp,-x*sy-y*cy*sp+z*cy*cp
    local h,wet,t,n1,n2,n3,n4,ridge,frost=read(xx,yy,zz)
    local grade,shade=0,1
    if h>0 then
     local lon,lat=atan2(xx,zz),asin(clamp(yy,-1,1))
     local l,r,u,d=height(lon-DL,lat),height(lon+DL,lat),height(lon,lat-DP),height(lon,lat+DP)
     local east,north=1024/(4*pi*math.max(.15,cos(lat))),512/(2*pi)
     local gx0,gy0,valid
     grade,gx0,gy0,valid=Pigment.grade(h,l,r,u,d,east,north)
     if valid then
      local gx,gy=(r-l)*east,(d-u)*north
      shade=clamp(1+(gx*.046+gy*.054)/sqrt(1+(gx*gx+gy*gy)*.085),.86,1.14)
     end
    end
    local r,g,b,mask=color(h,wet,t,n1,n2,n3,n4,ridge,frost,xx,yy,zz,grade,true)
    local light=clamp(x*sunx+y*suny+z*sunz,0,1)
    local water=mask<.1 and 1 or 0
    local ice=mask>.51 and 1 or 0
    local gleam=clamp(2*light*z-sunz,0,1)^24*water
    local haze=(1-z)^4.2*(.475-water*.115-ice*.09)
    local a=clamp(e*52,0,1)
    local function channel(v,k,reflection,rim)
     local ink=byte(v*shade)/255
     local col=ink*(.62+.72*light)+ink*k*(1-light)+gleam*reflection
     return byte((col*(1-haze)+rim*haze)*a)
    end
    out[at]=string.char(channel(r,.075,.10,.28),channel(g,.12,.19,.50),channel(b,.17,.175,.61),byte(a))
   end
   if checkpoint and at%16==0 then checkpoint() end
  end
 end
 return table.concat(out),yaw,pitch
end
return M
