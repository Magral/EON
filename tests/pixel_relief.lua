local M={}
function M.run()
 local previous_hash,previous_buffer=_G.hash,_G.buffer
 local previous_socket=package.loaded.socket
 if not previous_socket then package.loaded.socket={} end
 _G.hash=function(s)return s end
 _G.buffer={
  create=function(n)return {size=n,position={},color={}} end,
  get_stream=function(data,k)return data[k] end,
 }
 local ok,err=pcall(function()
  local Patch=require "pixel.patch"
  local function context(wet)
   return {dir={x=0,y=0,z=1},seed=23,kind="temperate",cache={},cached=0,
    sample=function(x,y) return .39+x*.19+y*.08,wet,.73,.4,.4,.4,.4,.25,.3,.2,0 end}
  end
  local ctx=context(.23)
  local _,right=Patch.chunk(ctx,1,0)
  local _,bottom=Patch.chunk(ctx,0,1)
  local _,center=Patch.chunk(ctx,0,0)
  local _,wet=Patch.chunk(context(.69),0,0)
  assert(center.outcrops>0 and center.outcrops<center.tile_count*.055,"limit the dry rock geometry budget")
  assert(wet.outcrops==0,"dry rock bands don't replace wet ground cover")
  local boundary=(Patch.N*.5+1)*Patch.STEP
  local epsilon=1e-6
  assert(Patch.chunk_at(boundary-epsilon)==0 and Patch.chunk_at(boundary)==1,"mesh edge lookup")
  assert(Patch.chunk_at(boundary-Patch.SIZE-epsilon)==-1 and Patch.chunk_at(boundary-Patch.SIZE)==0,"negative edge lookup")
  -- Exercise the same lookup the camera uses when crossing the join.
  local Stream=require "pixel.stream"
  local grid={["0:0"]={facts=center},["1:0"]={facts=right},["0:1"]={facts=bottom}}
  local camera={grid=grid}
  for i=0,12 do
   local p=boundary-Patch.STEP+i*Patch.STEP/6
   assert(Stream.height(camera,p,6),"camera height across east join")
   assert(Stream.height(camera,6,p),"camera height across south join")
  end
  local moved=0
  for i=0,100 do
   local p=i*.32
   local a,_,terraced=center.bed(boundary-epsilon,p)
   local b=right.bed(boundary+epsilon,p)
   assert(math.abs(a-b)<.0001,"dry east join")
   if math.abs(a-terraced)>epsilon then moved=moved+1 end
   a=center.bed(p,boundary-epsilon)
   b=bottom.bed(p,boundary+epsilon)
   assert(math.abs(a-b)<.0001,"dry south join")
   a,_,terraced=wet.bed(p,p)
   assert(a==terraced,"wet ground retains terraces")
  end
  assert(moved>50,"probe must exercise slope blending")
 end)
 _G.hash,_G.buffer=previous_hash,previous_buffer
 package.loaded.socket=previous_socket
 if not previous_socket then package.loaded["pixel.stream"]=nil end
 assert(ok,err)
end
return M
