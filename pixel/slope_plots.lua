-- Only for a visible, already-inhabited land site where no ordinary plot fit.
-- Keep earlier successful layouts intact. This is placement, not construction
-- in the simulation. A bad slope, submerged strip or missing chunk can yield 0.
local M={}
local sqrt,cos,sin,ceil=math.sqrt,math.cos,math.sin,math.ceil
local ANGLE=2.39996323
local GRADE=1.34 -- up to four local one-third-height terrain steps
local DRY=.4
local function overlaps(plots,x,z,w,d)
 for _,p in ipairs(plots) do
  if math.abs(p.x-x)<p.w+w+.55 and math.abs(p.z-z)<p.d+d+.55 then return true end
 end
 return false
end
local function support(bed,x,z,w,d,nx,nz)
 local lo,hi=math.huge,-math.huge
 local bottom,top=math.huge,-math.huge
 for iz=0,nz do for ix=0,nx do
  local h,tree,level=bed(x+w*(2*ix/nx-1),z+d*(2*iz/nz-1))
  if not h or h<DRY or tree then return end
  level=level or h
  lo,hi=math.min(lo,level),math.max(hi,level)
  bottom,top=math.min(bottom,h),math.max(top,h)
  if hi-lo>GRADE or top-bottom>GRADE then return end
 end end
 return bottom,top
end
function M.find(bed,x,z,region,count,step)
 local out={}
 for i=1,math.min(count,8) do
  local radius=i==1 and 0 or 4.28*sqrt(i-1)
  local a=i*ANGLE+(region%19)*.132
  local px,pz=x+radius*cos(a),z+radius*sin(a)
  local w=.77*(i==1 and 2.05 or 1.14+(i%3)*.14)
  local d=.77*(i==1 and 1.88 or 1.27+(i%2)*.24)
  local best
  for j=0,16 do
   local r=.60*sqrt(j)
   local sx,sz=px+r*cos(j*ANGLE),pz+r*sin(j*ANGLE)
   if not overlaps(out,sx,sz,w,d) then
    local low,high=support(bed,sx,sz,w,d,2,2)
    if low and (not best or (high-low)*2+r*.45<best.cost) then
     -- Check across the whole foundation, including the entrance landing.
     -- A lattice denser than the terrain step visits every intersected cell.
     low,high=support(bed,sx,sz,w,d,ceil(2*w/(step*.75)),ceil(2*d/(step*.75)))
     if low then
      local cost=(high-low)*2+r*.45
      if not best or cost<best.cost then
       best={x=sx,z=sz,w=w,d=d,lo=low,hi=high,index=i,cost=cost}
      end
     end
    end
   end
  end
  if best then out[#out+1]=best end
 end
 return out
end
return M
