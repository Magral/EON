-- Plausible visual shorthand for aquatic settlements, not a second simulation.
-- Modules are anchored to a settled ocean cell and fitted to the local shore.
local M={}
local cos,sin,sqrt=math.cos,math.sin,math.sqrt
local function clear(water,x,z,r)
 if not water(x,z) then return false end
 -- Sample the footprint as well as its perimeter, so a small island
 -- inside the ring doesn't become an apparent open pool.
 local n=math.ceil(r/.58)
 for j=-n,n do for i=-n,n do
  if i*i+j*j<=n*n and not water(x+i*r/n,z+j*r/n) then return false end
 end end
 for i=0,15 do
  local a=i*math.pi/8
  if not water(x+r*cos(a),z+r*sin(a)) then return false end
 end
 return true
end
function M.draw(x,z,count,seed,sector,water,quad)
 local nodes={}
 local turn=((seed%97+sector*13)%31)/31*2*math.pi
 for i=1,math.min(12,count) do
  local k=i-1
  local a=turn+k*2.39996323
  local d=k==0 and 0 or 6.85*sqrt(k)
  local r=i==1 and 3.05 or 1.68+(i%3)*.17
  local px,pz=x+d*cos(a),z+d*sin(a)
  if clear(water,px,pz,r+.40) then
   nodes[#nodes+1]={x=px,z=pz,r=r,angle=a,i=i}
  end
 end
 local function at(p,t,r,h)
  return {p.x+cos(t)*r,h,p.z+sin(t)*r}
 end
 local function tint(rgb,f) return {rgb[1]*f,rgb[2]*f,rgb[3]*f} end
 local coral,light,lower={.64,.35,.23},{.94,.72,.44},{.29,.34,.28}
 -- Inner pools keep the water visible. Sloped shell walls, broken canopy ribs,
 -- and mosaic rim panels are distinct from a village on dry land.
 for _,p in ipairs(nodes) do
  for j=0,11 do
   local a,b=p.angle+j*math.pi/6,p.angle+(j+1)*math.pi/6
   local tone=.89+.16*cos(a+.66)+.06*((p.i+j)%3)
   local r=p.r
   quad(at(p,a,r,-.09),at(p,b,r,-.09),at(p,b,r*.92,.29),at(p,a,r*.92,.29),tint(lower,tone))
   quad(at(p,a,r*.92,.29),at(p,b,r*.92,.29),at(p,b,r*.70,.56),at(p,a,r*.70,.56),tint(light,tone))
   quad(at(p,a,r*.70,.56),at(p,b,r*.70,.56),at(p,b,r*.62,.11),at(p,a,r*.62,.11),tint(coral,tone))
   if (j+p.i)%4<2 then
    local ridge=.95+(p.i==1 and .39 or .14)+.13*sin(j+1)
    quad(at(p,a+.06,r*.87,.31),at(p,b-.06,r*.87,.31),
         at(p,b-.09,r*.66,ridge),at(p,a+.09,r*.66,ridge),tint(coral,tone*1.14))
    quad(at(p,a+.09,r*.66,ridge),at(p,b-.09,r*.66,ridge),
         at(p,b-.09,r*.52,.70),at(p,a+.09,r*.52,.70),tint(light,tone))
   end
  end
 end
 -- Add short links only over continuous open water. They are part of the
 -- procedural artwork and do not stand for historical trade routes.
 local links=0
 for i=2,#nodes do
  local b=nodes[i]
  local a,d
  for j=1,i-1 do
   local other=nodes[j];local D=(b.x-other.x)^2+(b.z-other.z)^2
   if not d or D<d then a,d=other,D end
  end
  if d and d<144 then
   d=sqrt(d)
   local dx,dz=(b.x-a.x)/d,(b.z-a.z)/d
   local first,last=a.r*.82,d-b.r*.82
   local function point(k,off,h)
    return {a.x+dx*k-dz*off,h,a.z+dz*k+dx*off}
   end
   local steps=math.max(1,math.ceil((last-first)/.46))
   local fits=last>first
   for j=0,steps do
    local jx=first+(last-first)*j/steps
    for _,side in ipairs({-.34,.34}) do
     local sample=point(jx,side,.20)
     if not water(sample[1],sample[3]) then fits=false end
    end
   end
   if fits then
    links=links+1
    for j=0,steps-1 do
     local k,l=first+(last-first)*j/steps,first+(last-first)*(j+1)/steps
     quad(point(k,-.34,.23),point(l,-.34,.23),point(l,.34,.23),point(k,.34,.23),tint(light,.69+.05*(j%3)))
    end
   end
  end
 end
 return #nodes,links
end
return M
