local C=require "pixel.coast_cut"
local function v(x,y,h)return {p={x,y,1},h=h,r=100} end
local function area(a,b,c)
 local a,b,c=a.p,b.p,c.p
 return ((b[1]-a[1])*(c[2]-a[2])-(b[2]-a[2])*(c[1]-a[1]))*.5
end
math.randomseed(41)
for i=1,3000 do
 local function h()return math.random(-8,8)/3 end
 local a,b,c,d,center=v(0,0,h()),v(1,0,h()),v(1,1,h()),v(0,1,h()),v(.5,.5,h())
 local parts,n=C.fan(center,a,b,c,d)
 local s,k=0,0
 for _,part in ipairs(parts) do
  for _,p in ipairs(part.poly) do
   assert(part.land and p.h>=0 or not part.land and p.h<=0)
  end
  for i=2,#part.poly-1 do
   local ar=area(part.poly[1],part.poly[i],part.poly[i+1]);assert(ar>-1e-12);s=s+ar;k=k+3
  end
 end
 assert(math.abs(s-1)<1e-10 and n==k and n==C.vertex_count(center,a,b,c,d), string.format("coverage=%.16f, actual=%d, expected=%d",s,k,n))
end
print("PASS: 3000 height combinations, no gaps/overlaps or wrong-sided vertices")
local function cube(face,u,v)
 local x,y,z
 if face==1 then x,y,z=u,v,1
 elseif face==2 then x,y,z=-u,v,-1
 elseif face==3 then x,y,z=1,v,-u
 elseif face==4 then x,y,z=-1,v,u
 elseif face==5 then x,y,z=u,1,-v
 else x,y,z=u,-1,v end
 local n=1/math.sqrt(x*x+y*y+z*z)
 return x*n,y*n,z*n
end
local n,checked=120,0
local function vec(f,u,v)return {cube(f,u,v)} end
local function near(a,b)return math.max(math.abs(a[1]-b[1]),math.abs(a[2]-b[2]),math.abs(a[3]-b[3]))<1e-12 end
for f=1,6 do
 for k=0,n-1 do
  for _,ij in ipairs({{-1,k},{n,k},{k,-1},{k,n}}) do
   local i,j=ij[1],ij[2]
   local g,a,b=C.across_face(cube,n,f,i,j)
   assert(g~=f)
   local u,v
   if i<0 or i>=n then u,v=(i<0 and 0 or n),j else u,v=i,(j<0 and 0 or n) end
   local q1=vec(f,2*u/n-1,2*v/n-1)
   local q2=vec(f,2*(u+(i>=0 and i<n and 1 or 0))/n-1,2*(v+(j>=0 and j<n and 1 or 0))/n-1)
   local found1,found2=false,false
   for _,q in ipairs({vec(g,2*a/n-1,2*b/n-1),vec(g,2*(a+1)/n-1,2*b/n-1),
        vec(g,2*a/n-1,2*(b+1)/n-1),vec(g,2*(a+1)/n-1,2*(b+1)/n-1)}) do
    found1,found2=found1 or near(q,q1),found2 or near(q,q2)
   end
   assert(found1 and found2,("seam %d => %d (%d,%d) -> (%d,%d)"):format(f,g,i,j,a,b))
   checked=checked+1
  end
 end
end
print("PASS: "..checked.." neighboring edge-cell pairs match both physical corners across cube faces")
