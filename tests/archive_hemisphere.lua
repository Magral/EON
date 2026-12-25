local E=require 'scripts.eon';local W=require 'scripts.world_slots';local T=require 'scripts.civilization_turn';local original=require 'pixel.tiles';local S=require 'pixel.surface_climate';local Theme=require 'pixel.theme';
local M=require "scripts.archive_hemisphere"
local function world(seed,year)
 local w=assert(W.new_standard(seed,true,true))
 if seed==3874973 then
  repeat
   local r=assert(T.start(w))
   while r.phase=="seeking" do w,r=T.advance_detached(w,function()return true end);assert(w,r)end
   if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
   elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",function()return true end))
   else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet")end
  until w.meta.year>=year
  assert(E.Save.boundary_stamp(w)=="6a8da41c")
 else
  while w.meta.year<year do
   local r=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
   if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w)end
  end
 end
 assert(w.meta.year==year);return w
end
for _,case in ipairs{{77,0},{1466206,138},{3874973,182}}do
local seed,year=unpack(case);local w=world(seed,year);local stamp=E.Save.boundary_stamp(w)
local entry={seed=seed,year=year,preview={regions=w.planet.map.regions,profile=w.planet.profile,portrait_source="world_current_map",portrait_year=year}}
local snap,key=M.snapshot(entry);assert(snap,key);local s=S.snapshot(w,false)
local read=original.relief_material_sampler(seed,s);local next=original.relief_material_sampler(seed,snap)
local t0=os.clock()
local profile=entry.preview.profile
local first=entry.preview.regions[1]
local function reject(fn,undo) fn(); assert(not M.snapshot(entry));undo() end
reject(function()entry.preview.portrait_source="historical_record"end,function()entry.preview.portrait_source="world_current_map" end)
reject(function()entry.preview.portrait_year=year-1 end,function()entry.preview.portrait_year=year end)
reject(function()entry.preview.profile=nil end,function()entry.preview.profile=profile end)
reject(function()entry.preview.regions[1]=nil end,function()entry.preview.regions[1]=first end)
local wet0=first.climate_mean_moisture
reject(function()first.climate_mean_moisture=nil end,function()first.climate_mean_moisture=wet0 end)
local t0sample=first.temperature;first.temperature=.123
local _,key2=M.snapshot(entry);assert(key2==key);first.temperature=t0sample
local annual0=first.climate_mean_temperature;first.climate_mean_temperature=annual0>.9 and annual0-.01 or annual0+.01
local _,key3=M.snapshot(entry);assert(key3~=key);first.climate_mean_temperature=annual0
local _,key4=M.snapshot(entry);assert(key4==key)
local original_sampler=original.relief_material_sampler
local plain=original.material_sampler(seed,s)
local checked=0;local direct_sea,direct_ice,direct_land=0,0,0
original.relief_material_sampler=function(pseed,psnap)
 local a,b=original_sampler(pseed,psnap)
 return a,function(h,wet,t,n1,n2,n3,n4,ridge,frost,x,y,z,grade,field_only)
  local H,W,T,N1,N2,N3,N4,R,F=read(x,y,z)
  assert(H==h and W==wet and T==t and N1==n1 and N2==n2 and N3==n3 and N4==n4 and R==ridge and F==frost)
  local r,g,bv,m=b(h,wet,t,n1,n2,n3,n4,ridge,frost,x,y,z,grade,field_only)
  local _,_,_,expected=plain(x,y,z)
  assert(m==expected and field_only==true)
  checked=checked+1
  if h>0 then direct_land=direct_land+1 elseif frost>.08 then direct_ice=direct_ice+1 else direct_sea=direct_sea+1 end
  return r,g,bv,m
 end
end

for _,size in ipairs{160,400}do
local max_slice,started,check=0,os.clock(),0
local data,yaw,pitch=M.raster(seed,snap,size,function()local now=os.clock();max_slice=math.max(max_slice,now-started);started=now;check=check+1 end)
assert(#data==size*size*4)
print(string.format("%d %d %d cpu %.3f max %.4f checks %d heading %.4f %.4f stamp %s",seed,year,size,os.clock()-t0,max_slice,check,yaw,pitch,stamp));t0=os.clock()
for k=1,#data,4 do local r,g,b,a=data:byte(k,k+3);assert(r<=a and g<=a and b<=a)end
local n=0
for y=-8,8 do for x=-8,8 do local x,y=x/10,y/10;local e=1-x*x-y*y;if e>0 then local z=math.sqrt(e);local cy,sy,cp,sp=math.cos(yaw),math.sin(yaw),math.cos(pitch),math.sin(pitch);local xx=x*cy-y*sy*sp+z*sy*cp;local yy=y*cp+z*sp;local zz=-x*sy-y*cy*sp+z*cy*cp;
local a={read(xx,yy,zz)};local b={next(xx,yy,zz)};for i=1,#a do assert(a[i]==b[i])end;n=n+1 end end end
assert(n==269 and E.Save.boundary_stamp(w)==stamp)
end
original.relief_material_sampler=original_sampler
assert(checked==direct_sea+direct_ice+direct_land and direct_sea>0 and direct_land>0)
print("PASS",seed,year,"ALL rendered center samples",checked,"sea",direct_sea,"ice",direct_ice,"land",direct_land,"snapshot key and fail closed")
end
