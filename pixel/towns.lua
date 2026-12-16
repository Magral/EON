-- Only draws visible settlements. The module never changes the world or its RNG.
local Patch=require "pixel.patch"
local Observe=require "pixel.observations"
local Reef=require "pixel.reef"
local function rooted_lineage(species,region)
 local lineage=species and (species.lineage_id or species.id)
 return species and species.role=="producer" and lineage and lineage:match("^[^/]+")=="spore_fern"
  and (region.biome=="rainforest" or region.biome=="temperate_forest")
end
local M={}
local floor,sin,cos,sqrt=math.floor,math.sin,math.cos,math.sqrt
local function bed(s,x,z)
 local dt,size=Patch.STEP,Patch.SIZE
 local i,j=floor((x-dt)/size+.5),floor((z-dt)/size+.5)
 local c=s.grid[i..":"..j]
 if c then return c.facts.bed(x,z) end
end
local function paint(c,k)
 return {c[1]*k,c[2]*k,c[3]*k}
end
function M.step(cam,world)
 local s=cam.stream
 if not s or not s.ready then return end
 if s.town_year==world.meta.year and s.town_revision==s.revision then return end
 s.town_year,s.town_revision=world.meta.year,s.revision
 local vertices={}
 local function tri(a,b,c,ink)
  for _,p in ipairs({a,b,c}) do vertices[#vertices+1]={p,ink} end
 end
 local function quad(a,b,c,d,ink) tri(a,b,c,ink);tri(a,c,d,ink) end
 local function slab(x,z,y,w,d,h,top,side)
  local a,b,c,e={x-w,y,z-d},{x+w,y,z-d},{x+w,y,z+d},{x-w,y,z+d}
  local A,B,C,E={x-w,y+h,z-d},{x+w,y+h,z-d},{x+w,y+h,z+d},{x-w,y+h,z+d}
  quad(A,B,C,E,top);quad(a,b,B,A,paint(side,.85));quad(b,c,C,B,paint(side,.69))
  quad(c,e,E,C,side);quad(e,a,A,E,paint(side,1.08))
 end
 local function vault(x,z,y,w,d,h,ink,profile)
  local bark=profile==1 and {.505,.369,.223} or profile==2 and {.445,.337,.227}
     or profile==3 and {.567,.405,.261} or {.55,.38,.235}
  local top=profile==1 and {.44,.52,.245} or profile==2 and {.29,.43,.207}
     or profile==3 and {.45,.46,.29} or paint(ink,1.04)
  local width=(profile==1 and .45 or profile==2 and .29 or .33)*w
  local entry_h=(profile==1 and .61 or profile==3 and .49 or .56)*h
  local front=z+d+.018
  local crown=profile==1 and .72 or profile==3 and 1.24 or 1
  local function at(a,q)
   local s=math.max(0,sin(a))
   local c=cos(a)
   local r=profile==2 and (1-.12*q*s) or 1
   local drift=profile==2 and (.16+.12*q)*s or 0
   return {x+w*(c*r+drift),y+h*s^crown*(1+(profile==2 and .09*q or 0)),z+q*d}
  end
  -- Solid rear cut and a recessed, readable opening on the sunlit face.
  for i=0,11 do
   local a,b=i*math.pi/12,(i+1)*math.pi/12
   local p,q=at(a,-1),at(b,-1)
   tri(p,q,{x,y,z-d},paint(bark,.83))
  end
  for i=0,19 do
   local a,b=i*math.pi/20,(i+1)*math.pi/20
   local p,q=at(a,1),at(b,1)
   local lo=(math.abs((p[1]+q[1])*.5-x)<width) and y+entry_h or y
   quad(p,q,{q[1],math.min(q[2],lo),front},{p[1],math.min(p[2],lo),front},paint(bark,.82+.16*sin(a)+.045*(i%3)))
  end
  slab(x,z+d-.22,y,width,.025,entry_h,{.12,.10,.069},{.12,.10,.069})
  for i=0,7 do
   local a,b=i*math.pi/8,(i+1)*math.pi/8
   local k=.66+.47*sin(a+.28)+.09*(i%2)
   quad(at(a,-1),at(b,-1),at(b,1),at(a,1),paint((i>=2 and i<=5) and top or ink,k))
   if i>=2 and i<=5 then
    local j0=.11+(i%3)*.10
    local p1,p2,p3,p4=at(a,-.52),at(b,-.52),at(b,j0),at(a,j0)
    for _,p in ipairs({p1,p2,p3,p4}) do p[2]=p[2]+.025 end
    quad(p1,p2,p3,p4,paint(top,k*1.24))
   end
  end
  for _,q in ipairs({-.86,.69}) do
   for i=0,7 do
    local a,b=i*math.pi/8,(i+1)*math.pi/8
    local band=profile==2 and .042 or .07
    local p1,p2,p3,p4=at(a,q-band),at(b,q-band),at(b,q+band),at(a,q+band)
    for _,p in ipairs({p1,p2,p3,p4}) do p[2]=p[2]+.07 end
    quad(p1,p2,p3,p4,paint(ink,1.18))
   end
  end
  slab(x,z+d+.36,y-.08,width+.10,.35,.12,{.59,.48,.30},{.40,.33,.23})
  for _,side in ipairs({-1,1}) do
   slab(x+side*width,z+d+.045,y,.077,.085,entry_h*.92,paint(ink,1.07),paint(ink,.71))
   local wx=x+side*w*.58
   local k=profile==1 and .16 or .105
   local light=profile==2 and {.75,.79,.43} or {.90,.74,.34}
   slab(wx,z+d+.055,y+h*.35,k,.043,profile==3 and .28 or .19,light,{.67,.43,.20})
  end
 end
 local function platform(p)
  local _,_,_,ground=bed(s,p.x,p.z)
  ground=ground or {.52,.40,.25}
  local stone={ground[1]*.70+.14,ground[2]*.74+.10,ground[3]*.71+.078}
  local y=p.hi+.09
  local border={{-1,-1},{1,-1},{1,1},{-1,1}}
  for j,pt in ipairs(border) do
   local nxt=border[j%4+1]
   for i=0,3 do
    local function point(f)
     local x=p.x+(pt[1]+(nxt[1]-pt[1])*f)*p.w
     local z=p.z+(pt[2]+(nxt[2]-pt[2])*f)*p.d
     local h=bed(s,x,z) or p.lo
     return {x,math.min(y-.03,h-.09),z},{x,y,z}
    end
    local a,b=point(i/4)
    local c,d=point((i+1)/4)
    quad(a,c,d,b,paint(stone,({.72,.59,.85,.96})[j]*(.89+.10*((i+j)%3))))
   end
  end
  local x,z,w,d=p.x,p.z,p.w,p.d
  quad({x-w,y,z-d},{x+w,y,z-d},{x+w,y,z+d},{x-w,y,z+d},stone)
  return y,stone
 end
 local function dwelling(p,y,stone,h,i)
  local x,z,w,d=p.x,p.z,p.w,p.d
  w,d=w*.90,d*.91
  local lintel=y+h*.68
  local rise=h*(.28+(i%3)*.035)
  local ridge=x+w*((i%3)-1)*.12
  local front=z+d
  local door=w*.25
  local entrance=y+h*.41
  local plaster={.79,.65,.44}
  local side=paint(plaster,.71)
  local function frontwall(lo,hi,B,T,ink)
   if hi>lo then quad({lo,B,front},{hi,B,front},{hi,T,front},{lo,T,front},ink) end
  end
  frontwall(x-w,x-door,y,lintel,plaster)
  frontwall(x+door,x+w,y,lintel,plaster)
  frontwall(x-door,x+door,entrance,lintel,plaster)
  quad({x-door,y,front-.05},{x+door,y,front-.05},{x+door,entrance,front-.05},{x-door,entrance,front-.05},{.159,.113,.075})
  quad({x-w,y,z-d},{x+w,y,z-d},{x+w,lintel,z-d},{x-w,lintel,z-d},side)
  quad({x-w,y,z-d},{x-w,y,front},{x-w,lintel,front},{x-w,lintel,z-d},paint(plaster,.82))
  quad({x+w,y,front},{x+w,y,z-d},{x+w,lintel,z-d},{x+w,lintel,front},paint(plaster,.68))
  local cap=lintel+rise
  for _,zz in ipairs({z-d,front}) do
   tri({x-w,lintel,zz},{x+w,lintel,zz},{ridge,cap,zz},paint(plaster,.79))
  end
  local roof=i%3==0 and {.56,.324,.183} or i%3==1 and {.65,.358,.196} or {.56,.413,.244}
  for edge=-1,1,2 do
   local far=x+edge*w*1.14
   for j=0,5 do
    local a=z-d-.15+(2*d+.30)*j/6
    local b=z-d-.15+(2*d+.30)*(j+1)/6
    local tint=paint(roof,(edge==-1 and .85 or 1.07)*(.94+.05*((j+i)%3)))
    quad({ridge,cap+.07,a},{far,lintel-.07,a},{far,lintel-.07,b},{ridge,cap+.07,b},tint)
   end
  end
  local wx0,wx1,wz=x-w*.76,x-w*.49,front+.013
  quad({wx0,y+h*.32,wz},{wx1,y+h*.32,wz},{wx1,y+h*.44,wz},{wx0,y+h*.44,wz},paint(stone,.55))
  local dx=door+.085
  local z1=front+.39
  local z2=front+.10
  local lo=math.max(y-.52,math.min(y-.045,bed(s,x,z1) or p.lo))
  slab(x,(z1+z2)*.5,lo-.07,dx,(z1-z2)*.5,y-lo+.06,stone,paint(stone,.80))
 end
 local function footway(from,to)
  local ax,az=from.x,from.z+from.d+.38
  local bx,bz=to.x,to.z+to.d+.38
  local dx,dz=bx-ax,bz-az
  local distance=sqrt(dx*dx+dz*dz)
  if distance<.1 then return end
  local steps=math.max(1,math.ceil(distance/.31))
  local ox,oz=-dz/distance*.28,dx/distance*.28
  for j=0,steps-1 do
   local s,e=j/steps,(j+1)/steps
   local x,z=ax+dx*s,az+dz*s
   local xx,zz=ax+dx*e,az+dz*e
   local y,_,level=bed(cam.stream,(x+xx)*.5,(z+zz)*.5)
   local yl,_,left=bed(cam.stream,(x+xx)*.5+ox,(z+zz)*.5+oz)
   local yr,_,right=bed(cam.stream,(x+xx)*.5-ox,(z+zz)*.5-oz)
   if y and yl and yr and y>0 and (left or yl)==(level or y) and (right or yr)==(level or y) then
    local h1,h2,h3,h4=y,y,y,y
    local offset=.028
    if (level and y~=level) or (left and yl~=left) or (right and yr~=right) then
     offset=.038
     h1=bed(cam.stream,x+ox,z+oz) or y
     h2=bed(cam.stream,xx+ox,zz+oz) or y
     h3=bed(cam.stream,xx-ox,zz-oz) or y
     h4=bed(cam.stream,x-ox,z-oz) or y
    end
    if math.max(h1,h2,h3,h4)-math.min(h1,h2,h3,h4)<=.96 then quad({x+ox,h1+offset,z+oz},{xx+ox,h2+offset,zz+oz},{xx-ox,h3+offset,zz-oz},{x-ox,h4+offset,z-oz},
     paint({.60,.50,.29},.88+.037*(j%4))) end
   end
  end
 end
 local towns=Observe.live(world)
 local societies,species={},{}
 for _,v in ipairs(world.civilization.societies or {}) do societies[v.id]=v end
 for _,v in ipairs(world.planet.biosphere.species or {}) do species[v.id]=v end
 local map=world.planet.map
 for _,t in ipairs(towns) do
  local region=map.regions[t.region_id]
  local X,Y,Z=Observe.xyz(map,region)
  local x,z=Patch.coordinates(s.ctx,X,Y,Z)
  local resident= societies[t.civilization_id]
  -- A local food/work receipt is not a forecast of the occupied architecture.
  local surface=not Observe.k2_habitat(t,resident)
  if surface and x and bed(s,x,z) and region.biome=="ocean" then
   local function water(px,pz)
    local y,_,_,_,ice=bed(s,px,pz)
    return y==0 and (ice or 0)<.35
   end
   local count=math.max(1,floor(math.sqrt(t.population)*.93+.01))
   local modules,links=Reef.draw(x,z,count,world.meta.seed,t.region_id,water,quad)
   if s.town_logged_year~=world.meta.year then
    print(("EON PIXEL REEF seed=%d year=%d sector=%d id=%s pop=%.3f modules=%d links=%d"):format(
      world.meta.seed,world.meta.year,t.region_id,t.id,t.population,modules,links))
   end
  elseif surface and x and bed(s,x,z) then
   local rooted=rooted_lineage(resident and species[resident.species_id],region)
   local count=math.min(24,math.max(1,floor(math.sqrt(t.population)*.93+.01)))
   local placed={}
   local bias=(t.region_id%19)*.132
   for i=1,count do
    local radius=i==1 and 0 or 4.28*sqrt(i-1)
    local a=i*2.39996323+bias
    local px,pz=x+radius*cos(a),z+radius*sin(a)
    local best
    for j=0,24 do
     local rr=j==0 and 0 or .60*math.sqrt(j)
     local sx,sz=px+rr*cos(j*2.39996323),pz+rr*sin(j*2.39996323)
     local w,d=i==1 and 2.05 or 1.14+(i%3)*.14,i==1 and 1.88 or 1.27+(i%2)*.24
     local lo,hi,trees=math.huge,-math.huge,0
     local surface_lo,surface_hi=math.huge,-math.huge
     for _,dx in ipairs({-w,0,w}) do for _,dz in ipairs({-d,0,d}) do
      local y,tree,level=bed(s,sx+dx,sz+dz)
      if y and y>0 then
       level=level or y
       lo,hi=math.min(lo,level),math.max(hi,level)
       surface_lo,surface_hi=math.min(surface_lo,y),math.max(surface_hi,y)
      else lo,hi=-1,99 end
      if tree then trees=trees+1 end
     end end
     local fits=lo>=.4 and hi-lo<=.68
     for _,p in ipairs(placed) do
      if math.abs(p.x-sx)<p.w+w+.55 and math.abs(p.z-sz)<p.d+d+.55 then fits=false;break end
     end
     local cost=(hi-lo)*2+trees*3+rr*.45
     if fits and (not best or cost<best.cost) then
      best={x=sx,z=sz,w=w,d=d,lo=surface_lo,hi=surface_hi,cost=cost}
     end
    end
    if best then
     local p=best
     placed[#placed+1]=p
     local ink=rooted and paint({.67,.45,.245},.89+.08*(i%3)) or {.80,.68,.44}
     local y,stone=platform(p)
     local h=i==1 and 2.92 or 1.94+(i%4)*.26
     if rooted then
      -- A dominant wide arch and two smaller silhouettes from the same
      -- rooted lineage. Growth retains earlier profiles and plot positions.
      local profile=i==1 and 1 or 2+(i+t.region_id+world.meta.seed)%2
      local rise=profile==2 and h*1.14 or profile==3 and h*.75 or h
      vault(p.x,p.z,y,p.w,p.d,rise,ink,profile)
     else
      dwelling(p,y,stone,h,i)
     end
    end
   end
   -- Decorative paths, not a record of trade or constructed roads.
   for i=2,#placed do
    local best,d=placed[1],math.huge
    for j=1,i-1 do
     local a,b=placed[i],placed[j]
     local v=(a.x-b.x)^2+(a.z-b.z)^2
     if v<d then best,d=b,v end
    end
    if d<125 then footway(best,placed[i]) end
   end
   if s.town_logged_year~=world.meta.year then
    print(("EON PIXEL TOWN seed=%d year=%d sector=%d id=%s pop=%.3f modules=%d rooted=%s x=%.3f z=%.3f"):format(
      world.meta.seed,world.meta.year,t.region_id,t.id,t.population,#placed,tostring(not not rooted),x,z))
   end
  end
 end
 s.town_logged_year=world.meta.year
 if #vertices==0 then tri({0,-10000,0},{0,-10000,0},{0,-10000,0},{0,0,0}) end
 local data=buffer.create(#vertices,{{name=hash("position"),type=buffer.VALUE_TYPE_FLOAT32,count=3},
  {name=hash("color"),type=buffer.VALUE_TYPE_FLOAT32,count=4}})
 local pos,col=buffer.get_stream(data,"position"),buffer.get_stream(data,"color")
 for i,v in ipairs(vertices) do
  local j,k=(i-1)*3,(i-1)*4
  pos[j+1],pos[j+2],pos[j+3]=v[1][1],v[1][2],v[1][3]
  col[k+1],col[k+2],col[k+3],col[k+4]=v[2][1],v[2][2],v[2][3],1
 end
 resource.set_buffer(hash("/pixel/towns.bufferc"),data)
end
return M
