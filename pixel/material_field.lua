local Tiles=require "pixel.tiles"
local Pigment=require "pixel.material_palette"
local M={WIDTH=1024,HEIGHT=512,SLICE=.002}
local sin,cos,pi,sqrt,floor=math.sin,math.cos,math.pi,math.sqrt,math.floor
local function clamp(v,a,b)return math.max(a,math.min(b,v))end
local function byte(x)return floor(clamp(x,0,1)*255+.5)end
function M.build(seed,snapshot)
 local w,h=M.WIDTH,M.HEIGHT
 local rgba=buffer.create(w*h,{{name=hash("rgba"),type=buffer.VALUE_TYPE_UINT8,count=4}})
 local out=buffer.get_stream(rgba,hash("rgba"))
 coroutine.yield() -- allocation is isolated from first sampling unit
 local sample,color=Tiles.relief_material_sampler(seed,snapshot)
 local lx,lz={},{}
 for i=0,w-1 do
  local a=((i+.5)/w-.5)*2*pi
  lx[i],lz[i]=sin(a),cos(a)
  if i%128==127 then coroutine.yield() end
 end
 local rows={{},{},{}}
 local function row(i)return rows[1+i%3]end
 local function shade(j,before,center,after)
  local a=((j+.5)/h-.5)*pi
  local y,ct=sin(a),cos(a)
  local east=w/(4*pi*math.max(.15,ct))
  local north=h/(2*pi)
  for i=0,w-1 do
   local k=j*w+i
   local p=i*9
   local elevation=center[p]
   local l,r,u,d=center[((i-1)%w)*9],center[((i+1)%w)*9],before[p],after[p]
   local grade=Pigment.grade(elevation,l,r,u,d,east,north)
   local red,green,blue,mask=color(elevation,center[p+1],center[p+2],center[p+3],center[p+4],center[p+5],
    center[p+6],center[p+7],center[p+8],lx[i]*ct,y,lz[i]*ct,grade,true)
   out[k*4+1],out[k*4+2],out[k*4+3],out[k*4+4]=byte(red),byte(green),byte(blue),byte(mask)
   if elevation>0 and math.min(l,r,u,d)>0 then
    local x=(r-l)*east
    local y=(d-u)*north
    local light=clamp(1+(x*.046+y*.054)/sqrt(1+(x*x+y*y)*.085),.86,1.14)
    for c=1,3 do out[k*4+c]=byte(out[k*4+c]/255*light)end
   end
   if i%64==63 then coroutine.yield() end
  end
 end
 for j=0,h-1 do
  local a=((j+.5)/h-.5)*pi
  local y,ct=sin(a),cos(a)
  local z=row(j)
  for i=0,w-1 do
   local p=i*9
   local a,b,c,d,e,f,g,ridge,frost=sample(lx[i]*ct,y,lz[i]*ct)
   z[p],z[p+1],z[p+2],z[p+3],z[p+4],z[p+5],z[p+6],z[p+7],z[p+8]=a,b,c,d,e,f,g,ridge,frost
   if i%64==63 then coroutine.yield() end
  end
  -- Derivative from genuine signed elevation only. Three rows bound
  -- scratch memory; no artificial ridge field or ocean shading.
  if j>0 then shade(j-1,row(math.max(0,j-2)),row(j-1),z) end
 end
 shade(h-1,row(h-2),row(h-1),row(h-1))
 return rgba
end
-- Opt-in true-height relief. Same worker / source snapshot as the ordinary
-- field; three nine-channel rows, two bounded RGBA textures, no new mesh.
function M.build_relief(seed,snapshot)
 local w,h=M.WIDTH,M.HEIGHT
 local rgba=buffer.create(w*h,{{name=hash("rgba"),type=buffer.VALUE_TYPE_UINT8,count=4}})
 local out=buffer.get_stream(rgba,hash("rgba"))
 coroutine.yield() -- split allocations across scheduling units
 local normals=buffer.create(w*h,{{name=hash("rgba"),type=buffer.VALUE_TYPE_UINT8,count=4}})
 local normal=buffer.get_stream(normals,hash("rgba"))
 coroutine.yield()
 local sample,color=Tiles.relief_material_sampler(seed,snapshot)
 local lx,lz,sy,cy={},{},{},{}
 for i=0,w-1 do
  local t=((i+.5)/w-.5)*2*pi
  lx[i],lz[i]=sin(t),cos(t)
  if i%128==127 then coroutine.yield() end
 end
 for j=0,h-1 do local t=((j+.5)/h-.5)*pi;sy[j],cy[j]=sin(t),cos(t) end
 local rows={{},{},{}}
 local function row(i)return rows[1+i%3]end
 local function expose(j,before,center,after)
  local east=w/(4*pi*math.max(.15,cy[j]));local north=h/(2*pi)
  for i=0,w-1 do
   local p=i*9
   local k=(j*w+i)*4
   local elevation=center[p]
   local l,r,u,d=center[((i-1)%w)*9],center[((i+1)%w)*9],before[p],after[p]
   local grade,gx,gy,valid=Pigment.grade(elevation,l,r,u,d,east,north)
   local red,green,blue,a=color(elevation,center[p+1],center[p+2],center[p+3],center[p+4],center[p+5],
    center[p+6],center[p+7],center[p+8],lx[i]*cy[j],sy[j],lz[i]*cy[j],grade)
   local alpha=byte(a)
   out[k+1],out[k+2],out[k+3],out[k+4]=byte(red),byte(green),byte(blue),alpha
   normal[k+1],normal[k+2],normal[k+3],normal[k+4]=floor(clamp(gx,-1,1)*127+128+.5),
    floor(clamp(gy,-1,1)*127+128+.5),valid and 255 or 0,alpha
   if i%64==63 then coroutine.yield() end
  end
 end
 for j=0,h-1 do
  local center=row(j)
  for i=0,w-1 do
   local p=i*9
   local a,b,c,d,e,f,g,ridge,frost=sample(lx[i]*cy[j],sy[j],lz[i]*cy[j])
   center[p],center[p+1],center[p+2],center[p+3],center[p+4],center[p+5],center[p+6],center[p+7],center[p+8]=a,b,c,d,e,f,g,ridge,frost
   if i%64==63 then coroutine.yield() end
  end
  if j>0 then expose(j-1,row(math.max(0,j-2)),row(j-1),center) end
 end
 expose(h-1,row(h-2),row(h-1),row(h-1))
 return rgba,normals
end
function M.new(owner,relief)
 return {owner=owner,task=coroutine.create(function()
  if relief then return M.build_relief(owner.seed,owner.snapshot) end
  return M.build(owner.seed,owner.snapshot)
 end)}
end
-- Explicit wall-clock budget, bounded continuation units and owner token.
-- No partial output is exposed, and replaced worlds are never uploaded.
function M.step(work,owner,clock,android_diagnostic)
 if not work or work.owner~=owner then return "stale" end
 if work.done then return "done" end
 -- The API35 SwiftShader diagnostic recorded only 5.93 updates/s. A
 -- separate, explicitly armed proof may spend up to 32 wall-ms plus one
 -- bounded continuation unit, while all ordinary and Linux callers keep 2ms.
 local deadline=clock()+(android_diagnostic and .032 or M.SLICE)
 repeat
  if android_diagnostic then work.probe_resumes=(work.probe_resumes or 0)+1 end
  local ok,data,relief=coroutine.resume(work.task)
  if not ok then work.done=true;work.task=nil;return "failed",data end
  if coroutine.status(work.task)=="dead" then
   work.done=true;work.task=nil;return "ready",data,relief
  end
 until clock()>=deadline
 return "pending"
end
return M
