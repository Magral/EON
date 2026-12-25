-- Illustrative earth-and-fiber forms, not a construction or materials ledger.
-- Keep the existing plots, survey points and courtyard. No jobs inferred.
local M={}
local min,max,sqrt,sin,cos=math.min,math.max,math.sqrt,math.sin,math.cos
local function tint(c,k)return {c[1]*k,c[2]*k,c[3]*k}end
local function mix(a,b,t)return {a[1]*(1-t)+b[1]*t,a[2]*(1-t)+b[2]*t,a[3]*(1-t)+b[3]*t} end
-- Rear-first, then either side, leaving a continuous front approach.
-- Expanding the settlement appends lots rather than moving earlier roofs.
function M.lot(i)
 local near={{0,-4.25},{-5.15,-3.0},{5.45,-2.15},{-5.65,3.55},{5.80,4.35},{-10.0,-5.7},{10.4,-5.8}}
 local p=near[i]
 if p then return p[1],p[2] end
 local r=7.15+1.6*sqrt(i-6); return cos(i*2.39996323)*r,-2.4+sin(i*2.39996323)*r
end
function M.draw(p,y,h,i,quad,tri)
 local x,z,w,d=p.x,p.z,p.w*.91,p.d*.91
 local door=w*.30
 local entrance=y+h*.66
 local wall=({{.63,.47,.29},{.69,.55,.37},{.594,.464,.32}})[i%3+1]
 local roof=({{.435,.398,.255},{.52,.47,.31},{.46,.425,.29}})[i%3+1]
 local stone={.36,.34,.27}
 local function pt(a,b,c)return {a,b,c}end
 local rounded=i==1 and .72 or i%2==0 and 1.18 or .86
 local lean=({.08,-.06,.12})[(i-1)%3+1]
 local hip=({.26,.39,.18})[(i-1)%3+1]
 local function at(a,q)
  local c,s=cos(a),max(0,sin(a))
  local tuck=math.abs(q)^3
  local rear=max(0,-q)^1.55
  local yy=y+h*(.12+.88*s^rounded)*(1-.055*tuck-hip*rear)
  return pt(x+w*(c*(1-.07*tuck-hip*.68*rear)+lean*s*(1-.22*q)),yy,z+d*q)
 end
 -- Solid curved shell of organic fiber covering a relatively low earth
 -- base. Longitudinal shoulders are not flat rectangles or roof decals.
 local N,M=12,5
 for j=0,M-1 do
  local u,v=-1+2*j/M,-1+2*(j+1)/M
  for k=0,N-1 do
   local a,b=k*math.pi/N,(k+1)*math.pi/N
   local angle=(a+b)*.5
   local light=.57+.43*sin(angle)+.19*cos(angle)
   local texture=.93+.042*((i+j*2+k)%4)
   local base=tint(roof,light*texture)
   if k==0 or k==N-1 then base=tint(wall,light*.88) end
   quad(at(a,u),at(b,u),at(b,v),at(a,v),base)
   -- The irregular narrow fiber fold goes along the curve of the shell,
   -- not six painted stripes running downward from a gabled roof.
   if j==3 then
    local A,B,C,D=at(a,u),at(b,u),at(b,u+.035),at(a,u+.035)
    for _,q in ipairs({A,B,C,D})do q[2]=q[2]+.025 end
    quad(A,B,C,D,tint(roof,light*1.12))
   end
  end
 end
 -- Base ring under the natural outward curve. Grounding is unchanged;
 -- keep all four foundations and their terrain sampling as before.
 for _,k in ipairs({0,N})do
  local a=k*math.pi/N
  for j=0,M-1 do
   local A,B=at(a,-1+2*j/M),at(a,-1+2*(j+1)/M)
   quad(pt(A[1],y,A[3]),pt(B[1],y,B[3]),B,A,tint(stone,.83+.14*((j+i)%3)))
  end
 end
 local front=z+d
 local function crown(u)
  return y+(entrance-y)*(.80+.20*sqrt(max(0,1-u*u)))
 end
 local function frontwall(q)
  local zz=z+d*q
  if q<0 then
   for n=0,N-1 do
    local A,B=at(n*math.pi/N,q),at((n+1)*math.pi/N,q)
    tri(A,B,pt(x,y,zz),tint(wall,.70+.05*(n%3)))
   end
   return
  end
  -- Follow the same polygonal rim as the roof. Interpolation also avoids
  -- allocating hundreds of trial points per rebuilding of the town mesh.
  local rim,xs={},{}
  for n=0,N do
   local p=at((N-n)*math.pi/N,q)
   rim[n+1]=p
   if p[1]<x-door or p[1]>x+door then xs[#xs+1]=p[1] end
  end
  xs[#xs+1]=x-door;xs[#xs+1]=x+door
  local function at_x(xx)
   for n=1,N do
    local a,b=rim[n],rim[n+1]
    if xx<=b[1] then return pt(xx,a[2]+(b[2]-a[2])*(xx-a[1])/(b[1]-a[1]),zz) end
   end
   return rim[N+1]
  end
  for n=1,7 do xs[#xs+1]=x-door+2*door*n/8 end
  table.sort(xs)
  for n=1,#xs-1 do
   local A,B=at_x(xs[n]),at_x(xs[n+1])
   local inside=q==1 and xs[n]>=x-door-1e-6 and xs[n+1]<=x+door+1e-6
   local color=tint(wall,(q==1 and 1 or .73)*(.94+.05*((n+i)%3)))
   local ya=inside and crown((xs[n]-x)/door) or y+.16
   local yb=inside and crown((xs[n+1]-x)/door) or y+.16
   quad(A,B,pt(B[1],min(B[2],yb),zz),pt(A[1],min(A[2],ya),zz),color)
   if not inside then
    quad(pt(A[1],y,zz+.009*q),pt(B[1],y,zz+.009*q),pt(B[1],min(B[2],yb),zz+.009*q),pt(A[1],min(A[2],ya),zz+.009*q),tint(stone,.86+.13*((i+n)%3)))
   end
  end
  -- Thick clay/fiber facing along the rounded cut; dark band below
  -- the outer crown makes the roof rest on the real facade.
  for n=0,N-1 do
   local a,b=n*math.pi/N,(n+1)*math.pi/N
   local A,B=at(a,q),at(b,q)
   local function inner(P)
    return pt(x+(P[1]-x)*.946,y+(P[2]-y)*.946,zz+.051*q)
   end
   A[3]=zz+.025*q;B[3]=zz+.025*q
   quad(A,B,inner(B),inner(A),tint(roof,.82+.31*sin((a+b)*.5)))
  end
 end
 frontwall(-1);frontwall(1)
 -- A true inset passage. Visible clay reveals, rounded shoulders and floor;
 -- the dark interior is narrow and warm, rather than a giant black hole.
 local inset=front-.19
 for n=0,7 do
  local u,v=-1+2*n/8,-1+2*(n+1)/8
  local A,B=pt(x+u*door,crown(u),front+.016),pt(x+v*door,crown(v),front+.016)
  local C,D=pt(x+v*door*.77,crown(v)-.05,inset),pt(x+u*door*.77,crown(u)-.05,inset)
  quad(A,B,C,D,tint(wall,.71+.075*(n%3)))
  quad(D,C,pt(C[1],y,inset),pt(D[1],y,inset),{.205,.162,.102})
 end
 for _,side in ipairs({-1,1})do
  local a,b=x+side*door,x+side*door*.77
  quad(pt(a,y,front+.016),pt(a,crown(side),front+.016),pt(b,crown(side)-.05,inset),pt(b,y,inset),tint(wall,side<0 and .64 or .89))
 end
 quad(pt(x-door,y+.025,front+.23),pt(x+door,y+.025,front+.23),
      pt(x+door*.77,y+.065,inset),pt(x-door*.77,y+.065,inset),tint(stone,1.28))
end
-- Bare earth and worn margins, not paved roads, buildings or measured
-- activity. Every triangular cell follows the same terrain sampled for
-- footprints; omit incomplete, iced, steep or tree-covered patches.
function M.court(bed,plots,x,z,quad)
 if #plots==0 then return end
 local step=.648
 local function patch(px,pz,weight)
  local points={}
  local lo,hi=math.huge,-math.huge
  local ground
  for i,q in ipairs({{0,0},{step,0},{step,step},{0,step}}) do
   local a,b=px+q[1],pz+q[2]
   local y,tree,_,c,ice=bed(a,b)
   if not y or y<.4 or tree or (ice or 0)>=.35 or not c then return end
   lo,hi=min(lo,y),max(hi,y)
   points[i]={a,y+.038,b};ground=c
  end
  if hi-lo>.36 then return end
  local clay={.59,.48,.30}
  local n=(math.floor(px*19+pz*7)%7-3)*.008
  local c=mix(ground,clay,min(.78,max(0,weight+n)))
  quad(points[1],points[2],points[3],points[4],c)
 end
 local cx,cz=x,z+2.10
 local function distance(a,b,px,pz)
  local dx,dz=b.x-a.x,b.z-a.z;local l=dx*dx+dz*dz
  local f=l>0 and min(1,max(0,((px-a.x)*dx+(pz-a.z)*dz)/l)) or 0
  return sqrt((px-a.x-f*dx)^2+(pz-a.z-f*dz)^2)
 end
 for iz=-16,16 do for ix=-20,20 do
  local px,pz=x+ix*step,z+iz*step
  local dx,dz=(px-cx)/3.35,(pz-cz)/2.30
  local r=sqrt(dx*dx+dz*dz)
  local weight=max(0,1.22-r)*.73
  for _,p in ipairs(plots)do
   local near={x=p.x,z=p.z+p.d+.18}
   local span=distance(near,{x=cx,z=cz},px+step*.5,pz+step*.5)
   weight=max(weight,(1.16-span)*.68)
  end
  if weight>.075 then patch(px,pz,weight)end
 end end
end
return M
