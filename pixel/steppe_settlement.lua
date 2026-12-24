-- Illustration, not a construction ledger. Preserve the steppe gable and
-- number of lots; this palette depicts only readily available earth, stone
-- and fiber at the earliest known era. No workshops, crops or jobs inferred.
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
 local apex=y+h
 local eave=y+h*.77
 local entrance=y+h*.69
 local door=w*.34
 local front=z+d
 local ridge=x+w*((i%3)-1)*.063
 local wall=({{.66,.48,.30},{.73,.54,.35},{.63,.43,.27}})[i%3+1]
 local roof=({{.53,.36,.19},{.62,.45,.25},{.57,.41,.22}})[i%3+1]
 local plinth={.34,.32,.24}
 local function side(ax,az,bx,bz,low,top,c)
  quad({ax,low,az},{bx,low,bz},{bx,top,bz},{ax,top,az},c)
 end
 -- Solid battered lower wall, irregular dry masonry and clay coat.
 local seam=y+.30
 local function wallpanel(ax,az,bx,bz,c)
  side(ax,az,bx,bz,seam,eave,c)
  for n=0,5 do
   local r1=n/6;local r2=(n+1)/6
   local A,B=ax+(bx-ax)*r1,az+(bz-az)*r1
   local C,D=ax+(bx-ax)*r2,az+(bz-az)*r2
   side(A,B,C,D,y,seam-.018,tint(plinth,.83+.14*((n+i)%3)))
  end
 end
 wallpanel(x-w,front,x-door,front,wall)
 wallpanel(x+door,front,x+w,front,wall)
 side(x-door,front,x+door,front,entrance,eave,wall)
 wallpanel(x+w,front,x+w,z-d,tint(wall,.67))
 wallpanel(x+w,z-d,x-w,z-d,tint(wall,.58))
 wallpanel(x-w,z-d,x-w,front,tint(wall,.81))
 side(x-door,front-.065,x+door,front-.065,y,entrance,{.21,.145,.075})
 side(x-door*.75,front-.029,x+door*.75,front-.029,y+.12,entrance-.06,{.092,.069,.043})
 for _,k in ipairs({-1,1})do
  local a=x+k*door
  local b=x+k*door*.75
  quad({a,y,front+.012},{b,y+.12,front-.032},{b,entrance-.06,front-.032},{a,entrance,front+.012},
       tint(wall,k<0 and .57 or .78))
 end
 -- Threshold is flanked by the wall's raised footing, not a fictional
 -- closed door. Vertical earthen seams catch low light at the corners.
 quad({x-door,y+.025,front+.23},{x+door,y+.025,front+.23},
      {x+door,y+.12,front-.06},{x-door,y+.12,front-.06},tint(plinth,1.22))
 for _,k in ipairs({-1,1})do
  local a=x+k*(w-.12)
  side(a-.09,front+.024,a+.09,front+.024,seam,eave-.02,tint(wall,k<0 and .87 or .74))
 end
 -- A broad and high entrance follows the standing body's proportions.
 -- Jambs and deeper recess are painted, not technologically distinct parts.
 for _,k in ipairs({-1,1}) do
  local a=x+k*door
  side(a-.073,front+.029,a+.073,front+.029,y,entrance+.065,{.35,.245,.136})
 end
 side(x-door-.10,front+.03,x+door+.10,front+.03,entrance,entrance+.14,{.40,.28,.15})
 for _,zz in ipairs({z-d,front})do
  tri({x-w,eave,zz},{x+w,eave,zz},{ridge,apex-.06,zz},tint(wall,zz==front and .91 or .63))
 end
 -- Broad thatched silhouettes. Three bands overlap below the ridge.
 -- Uneven reeds and sun-facing edge strips stay visible at small scale.
 local rear,near=z-d-.25,z+d+.25
 local function roofpoint(k,t,s)
  local a=x+k*w*1.09
  return {ridge+(a-ridge)*t,apex+(eave-.07-apex)*t, rear+(near-rear)*s}
 end
 for k=-1,1,2 do
  local light=k==1 and 1.10 or .82
  for band=0,3 do
   local a,b=band/4,(band+1)/4
   for n=0,6 do
    local u,v=n/7,(n+1)/7
    local c=tint(roof,light*(1.025-.055*band+.035*((n+i+band)%3)))
    quad(roofpoint(k,a,u),roofpoint(k,a,v),roofpoint(k,b,v),roofpoint(k,b,u),c)
    local A,B,C,D=roofpoint(k,b-.032,u),roofpoint(k,b-.032,v),roofpoint(k,b,v),roofpoint(k,b,u)
    A[2]=A[2]+.025;B[2]=B[2]+.025;C[2]=C[2]+.04;D[2]=D[2]+.04
    quad(A,B,C,D,tint(roof,light*1.18))
   end
  end
 end
 -- Rounded ridge cap, shaded downturned lip.
 for j=0,5 do
  local a,b=rear+(near-rear)*j/6,rear+(near-rear)*(j+1)/6
  quad({ridge-.12,apex-.064,a},{ridge+.12,apex-.064,a},{ridge+.12,apex-.064,b},{ridge-.12,apex-.064,b},tint(roof,1.26))
 end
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
