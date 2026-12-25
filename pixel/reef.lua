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
function M.draw(x,z,count,seed,sector,water,quad,layout)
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
 local light={.94,.72,.44}
 local palettes={
  {{.306,.504,.451},{.49,.73,.60},{.60,.48,.33}},
  {{.287,.426,.534},{.43,.67,.77},{.62,.49,.33}},
  {{.557,.294,.206},{.79,.477,.31},{.58,.44,.28}}
 }
 local footing={.243,.328,.315}
 -- Doors and bays occupy only the old ring. A low curved roof covers
 -- part of the outer walk, leaving the inner pool open and links below.
 for _,p in ipairs(nodes) do
  local variants=palettes[1+(seed%7+sector%9+p.i*2)%3]
  local outer,lit,stone=variants[1],variants[2],variants[3]
  local start=1+(p.i*3+sector)%6
  local n=p.i==1 and 5 or 3+(p.i%2)
  local shell_h=p.i==1 and .61 or .39+.05*(p.i%3)
  local rise=p.i==1 and .27 or .15
  local function q(t,u,h) return at(p,t,u*p.r,h) end
  local function roof(t)
   local f=math.max(0,math.min(1,(t-start)/n))
   local s=math.max(0,sin(math.pi*f))
   local crest=s^.83*shell_h*(1.16-f*.26)
   local lip=.52+rise+s*.73
   return lip,lip+.19+crest
  end
  for j=0,11 do
   local a,b=p.angle+j*math.pi/6,p.angle+(j+1)*math.pi/6
   local k=.92+.19*cos((a+b)*.5+.66)+.043*((p.i+j)%3)
   -- The base is almost submerged, not a row of floating yellow marks.
   quad(q(a,1,-.09),q(b,1,-.09),q(b,.953,.235),q(a,.953,.235),tint(footing,k))
   local overhang=j>=start and j<start+n
   local lip=overhang and .46 or .38+.029*sin(j+p.i)
   quad(q(a,.953,.235),q(b,.953,.235),q(b,.696,lip),q(a,.696,lip),
    tint(stone,k*(overhang and .86 or 1.27)))
   quad(q(a,.696,lip),q(b,.696,lip),q(b,.620,.10),q(a,.620,.10),tint(footing,k*.78))
   if overhang then
    local h1,m1=roof(j)
    local h2,m2=roof(j+1)
    local from,to=a+.016,b-.016
    -- Recessed material breaks up the outside wall below the lip,
    -- rather than turning the shell into a fin with no lower volume.
    quad(q(from,.914,.275),q(to,.914,.275),q(to,.914,h2-.072),q(from,.914,h1-.072),
     tint(stone,k*((j==start or j==start+n-1) and .88 or .65)))
    quad(q(a,1,h1),q(b,1,h2),q(b,.778,m2),q(a,.778,m1),tint(lit,k*(j%3==0 and 1.08 or .95)))
    quad(q(a,.778,m1),q(b,.778,m2),q(b,.511,h2-.058),q(a,.511,h1-.058),tint(outer,k))
    if j==start or j==start+n-1 then
     local endt,tall,crest=a,h1,m1
     if j>start then endt,tall,crest=b,h2,m2 end
     quad(q(endt,.914,.275),q(endt,.620,.10),q(endt,.511,tall-.058),q(endt,.778,crest),
      tint(stone,k*.78))
    end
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
    if layout then layout.bridges[#layout.bridges+1]={a,b} end
    for j=0,steps-1 do
     local k,l=first+(last-first)*j/steps,first+(last-first)*(j+1)/steps
     quad(point(k,-.34,.23),point(l,-.34,.23),point(l,.34,.23),point(k,.34,.23),tint(light,.69+.05*(j%3)))
    end
   end
  end
 end
 if layout then layout.nodes=nodes end
 return #nodes,links
end
return M
