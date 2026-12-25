local Patch=require "pixel.patch"
local socket=require "socket"
local function bounds_enabled()
 return sys and type(sys.get_config_int)=="function" and sys.get_config_int("eon.test_stock_cull",0)==1
  and buffer and type(buffer.set_metadata)=="function" and resource and type(resource.get_buffer)=="function"
end
local function install_bounds(path,bounds)
 local live=resource.get_buffer(path)
 if not live then return false end
 return buffer.set_metadata(live,hash("AABB"),bounds,buffer.VALUE_TYPE_FLOAT32)~=false
end
local M={SIZE=Patch.SIZE,SLOTS=25}
local key=function(x,z)return x..":"..z end
local function slotname(i)return hash(("/pixel/chunk%02d.bufferc"):format(i)) end
local function empty_buffer()
 local d=buffer.create(3,{{name=hash("position"),type=buffer.VALUE_TYPE_FLOAT32,count=3},
                           {name=hash("color"),type=buffer.VALUE_TYPE_FLOAT32,count=4}})
 local p,c=buffer.get_stream(d,"position"),buffer.get_stream(d,"color")
 for i=0,2 do
  local j,k=i*3,i*4
  p[j+1],p[j+2],p[j+3]=0,-10000,0
  c[k+1],c[k+2],c[k+3]=0,0,0,1
 end
 return d
end
local function ring(s,x,z)
 for j=-1,1 do for i=-1,1 do
  if not s.grid[key(x+i,z+j)] then return false end
 end end
 return true
end
local function retarget(s,steering)
 local cx,cz=s.cx,s.cz
 local queue,keep={},{}
 for j=-2,2 do for i=-2,2 do
  local x,z=cx+i,cz+j
  local k=key(x,z)
  local near=math.abs(i)<=1 and math.abs(j)<=1
  local forward=math.abs(i-s.dx)<=1 and math.abs(j-s.dz)<=1
  keep[k]=true
  if not s.grid[k] and (near or s.ready) then
   local cost=math.abs(i)*.83+math.abs(j)
   queue[#queue+1]={key=k,x=x,z=z,d=(near and 0 or forward and 10 or 20)+cost}
  end
 end end
 table.sort(queue,function(a,b) if a.d==b.d then return a.key<b.key end;return a.d<b.d end)
 s.queue=queue
 if s.work then
  local p=s.work.p
  local ahead=queue[1]
  -- A far tile behind the camera must not delay the strip needed for crossing.
  -- Keep work on the visible ring or in the new direction.
  local near=math.abs(p.x-cx)<=1 and math.abs(p.z-cz)<=1
  local forward=math.abs(p.x-cx-s.dx)<=1 and math.abs(p.z-cz-s.dz)<=1
  if not keep[p.key] or (steering and ahead and ahead.d<15 and not near and not forward) then
   s.work=nil
  end
 end
 local empty
 for k,c in pairs(s.grid) do
  if not keep[k] then
   empty=empty or empty_buffer()
   resource.set_buffer(slotname(c.slot),empty)
   s.slots[c.slot]=nil
   s.grid[k]=nil
   s.revision=(s.revision or 0)+1
  end
 end
end
function M.clear(s)
 local empty=empty_buffer()
 for i=1,M.SLOTS do resource.set_buffer(slotname(i),empty) end
 if s then s.dead=true end
end
-- Before the surface is visible, release only the buffers actually installed
-- by this visit. A suspended chunk coroutine has not acquired a slot.
function M.abandon_preload(s)
 if not s or s.dead or s.ready then return false end
 local empty
 for i in pairs(s.slots) do
  empty=empty or empty_buffer()
  resource.set_buffer(slotname(i),empty)
 end
 s.grid,s.slots,s.queue,s.work,s.dead={},{},{},nil,true
 return true
end
function M.new(ctx,x,z)
 local enabled=bounds_enabled() and true or false
 x,z=x or 0,z or 0
 local s={ctx=ctx,grid={},slots={},cx=x==0 and 0 or Patch.chunk_at(x),cz=z==0 and 0 or Patch.chunk_at(z),dx=0,dz=0,x=x,z=z,bounds_ok=enabled}
 ctx.want_bounds=enabled
 retarget(s)
 return s
end
function M.step(s)
 if not s or s.dead then return end
 local deadline=socket.gettime()+(s.ready and .0037 or .013)
 repeat
  if not s.work then
   local p=table.remove(s.queue,1)
   if not p then return end
   if not s.grid[p.key] then
    s.work={p=p,co=coroutine.create(function()return Patch.chunk(s.ctx,p.x,p.z)end)}
   end
  end
  if s.work then
   local w=s.work
   local ok,data,facts=coroutine.resume(w.co)
   if not ok then error(debug.traceback(w.co,data),0) end
   if coroutine.status(w.co)=="dead" then
    local i=1
    while s.slots[i] do i=i+1 end
    assert(i<=M.SLOTS)
    local url=slotname(i)
    resource.set_buffer(url,data)
    if s.bounds_ok then
     -- Bounds belong to the live destination, even when set_buffer reuses it.
     -- A failed metadata update can leave old bounds on that buffer. Keep
     -- this stream drawable, but disallow its frustum on the very next bake.
     local ok,written=false,false
     if facts.bounds then ok,written=pcall(install_bounds,url,facts.bounds) end
     if not ok or not written then s.bounds_ok=false; s.ctx.want_bounds=false end
    end
    s.slots[i]=w.p.key
    s.grid[w.p.key]={slot=i,facts=facts,mesh=data};s.revision=(s.revision or 0)+1
    print(("EON PATCH CHUNK key=%s"):format(w.p.key))
    s.work=nil
    if not s.ready and math.abs(w.p.x-s.cx)<=1 and math.abs(w.p.z-s.cz)<=1 then
     s.prepared=(s.prepared or 0)+1
    end
    if not s.ready and ring(s,s.cx,s.cz) then
     s.ready=true;retarget(s)
     print(("EON PATCH WINDOW cx=%d cz=%d"):format(s.cx,s.cz))
    end
    -- Do not upload several large buffers in a single frame.
    return
   end
  end
 until socket.gettime()>=deadline
end
function M.height(s,x,z)
 local function at(px,pz)
  local i,j=Patch.chunk_at(px),Patch.chunk_at(pz)
  local tile=s.grid[key(i,j)]
  return tile and tile.facts.bed(px,pz)
 end
 local middle=at(x,z)
 if middle==nil then return end
 local d=Patch.STEP*1.25
 return (middle*2+(at(x-d,z) or middle)+(at(x+d,z) or middle)+
        (at(x,z-d) or middle)+(at(x,z+d) or middle))/6
end
function M.follow(s,wantx,wantz,dt)
 local size=M.SIZE
 local x,z=s.cx*size,s.cz*size
 local function sign(v)return v<0 and -1 or 1 end
 local function intent(w,c,p)
  if math.abs(w-c)>size*.12 then return sign(w-c) end
  return p
 end
 local dx,dz=intent(wantx,x,s.dx),intent(wantz,z,s.dz)
 if s.dx~=dx or s.dz~=dz then s.dx,s.dz=dx,dz;retarget(s,true) end
 local ix,iz=s.cx,s.cz
 local function next_axis(v,c)
  if math.abs(v-c)>size*.56 then return sign(v-c) end
  return 0
 end
 local shiftx,shiftz=next_axis(s.x,x),next_axis(s.z,z)
 if (shiftx~=0 or shiftz~=0) and ring(s,ix+shiftx,iz+shiftz) then
  ix,iz=ix+shiftx,iz+shiftz
 elseif shiftx~=0 and ring(s,ix+shiftx,iz) then ix=ix+shiftx
 elseif shiftz~=0 and ring(s,ix,iz+shiftz) then iz=iz+shiftz end
 if ix~=s.cx or iz~=s.cz then
  s.cx,s.cz=ix,iz;retarget(s)
  print(("EON PATCH WINDOW cx=%d cz=%d"):format(ix,iz))
 end
 local function bound(w,c,here,n,p)
  local delta=w-c
  local ahead=(delta>=0 and p) or (delta<0 and n)
  -- With a ready outer strip, motion isn't tied to the current center.
  if not ahead then
   local margin=size*.62
   local free=math.max(0,margin-(delta>=0 and here-c or c-here))
   if (w-here)*delta>0 and free<size*.16 then
    w=here+(w-here)*math.min(1,free/(size*.16))
   end
   w=math.max(c-margin,math.min(c+margin,w))
  end
  return w
 end
 x,z=s.cx*size,s.cz*size
 local goalx=bound(wantx,x,s.x,ring(s,s.cx-1,s.cz),ring(s,s.cx+1,s.cz))
 local goalz=bound(wantz,z,s.z,ring(s,s.cx,s.cz-1),ring(s,s.cx,s.cz+1))
 if math.abs(goalx-x)>size*.62 and math.abs(goalz-z)>size*.62
   and not ring(s,s.cx+sign(goalx-x),s.cz+sign(goalz-z)) then
  -- Two ready orthogonal strips do not imply their shared corner is loaded.
  if math.abs(goalx-s.x)>=math.abs(goalz-s.z) then goalz=bound(wantz,z,s.z,false,false)
  else goalx=bound(wantx,x,s.x,false,false) end
 end
 local vx,vz=(goalx-s.x),(goalz-s.z)
 local dist=math.sqrt(vx*vx+vz*vz)
 if dist>0 then
  local f=math.min(1-math.exp(-19*dt),dt*97/dist)
  s.x,s.z=s.x+vx*f,s.z+vz*f
 end
 return s.x,s.z
end
return M
