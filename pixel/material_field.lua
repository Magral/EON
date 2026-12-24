local Tiles=require "pixel.tiles"
local M={WIDTH=1024,HEIGHT=512,SLICE=.002}
local sin,cos,pi,sqrt,floor=math.sin,math.cos,math.pi,math.sqrt,math.floor
local function clamp(v,a,b)return math.max(a,math.min(b,v))end
local function byte(x)return floor(clamp(x,0,1)*255+.5)end
function M.build(seed,snapshot)
 local w,h=M.WIDTH,M.HEIGHT
 local rgba=buffer.create(w*h,{{name=hash("rgba"),type=buffer.VALUE_TYPE_UINT8,count=4}})
 local out=buffer.get_stream(rgba,hash("rgba"))
 coroutine.yield() -- allocation is isolated from first sampling unit
 local sample=Tiles.material_sampler(seed,snapshot)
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
  local east=w/(4*pi*math.max(.15,cos(a)))
  local north=h/(2*pi)
  for i=0,w-1 do
   local k=j*w+i
   local l,r,u,d=center[(i-1)%w],center[(i+1)%w],before[i],after[i]
   if center[i]>0 and math.min(l,r,u,d)>0 then
    local x=(r-l)*east
    local y=(d-u)*north
    local p=clamp(1+(x*.046+y*.054)/sqrt(1+(x*x+y*y)*.085),.86,1.14)
    for c=1,3 do out[k*4+c]=byte(out[k*4+c]/255*p)end
   end
   if i%128==127 then coroutine.yield() end
  end
 end
 for j=0,h-1 do
  local a=((j+.5)/h-.5)*pi
  local y,ct=sin(a),cos(a)
  local z=row(j)
  for i=0,w-1 do
   local r,g,b,mask,height=sample(lx[i]*ct,y,lz[i]*ct)
   local k=j*w+i
   out[k*4+1],out[k*4+2],out[k*4+3],out[k*4+4]=byte(r),byte(g),byte(b),byte(mask)
   z[i]=height
   if i%64==63 then coroutine.yield() end
  end
  -- Derivative from genuine signed elevation only. Three rows bound
  -- scratch memory; no artificial ridge field or ocean shading.
  if j>0 then shade(j-1,row(math.max(0,j-2)),row(j-1),z) end
 end
 shade(h-1,row(h-2),row(h-1),row(h-1))
 return rgba
end
function M.new(owner)
 return {owner=owner,task=coroutine.create(function()return M.build(owner.seed,owner.snapshot)end)}
end
-- Explicit wall-clock budget, bounded continuation units and owner token.
-- No partial output is exposed, and replaced worlds are never uploaded.
function M.step(work,owner,clock)
 if not work or work.owner~=owner then return "stale" end
 if work.done then return "done" end
 local deadline=clock()+M.SLICE
 repeat
  local ok,data=coroutine.resume(work.task)
  if not ok then work.done=true;work.task=nil;return "failed",data end
  if coroutine.status(work.task)=="dead" then
   work.done=true;work.task=nil;return "ready",data
  end
 until clock()>=deadline
 return "pending"
end
return M
