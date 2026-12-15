local M={}
function M.run()
 local previous_hash,previous_buffer=_G.hash,_G.buffer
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
  local boundary=(Patch.N*.5+1)*Patch.STEP
  local epsilon=1e-6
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
 assert(ok,err)
end
return M
