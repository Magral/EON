local E=require "scripts.eon"
local Surface=require "pixel.surface_climate"
local Pigment=require "pixel.material_palette"
local CoastCut=require "pixel.coast_cut"
local M={RES=120}
local clamp=function(x,a,b)return math.max(a,math.min(b,x))end
local floor,sqrt,sin,cos,abs=math.floor,math.sqrt,math.sin,math.cos,math.abs
local tau=math.pi*2
local function fract(x)return x-floor(x)end
local function mix(a,b,t)return a+(b-a)*t end
local function fade(t)return t*t*(3-2*t)end
local function lattice_base(x,y,z,s)
 return (x*13007+y*19309+z*18913+s*12457)%65521
end
local function lattice_hash(n)
 return (n*(n+21911)%65521)/65521
end
local function hash3(x,y,z,s)
 return lattice_hash(lattice_base(x,y,z,s))
end
local function noise(x,y,z,s)
 local a,b,c=floor(x),floor(y),floor(z)
 local u,v,w=fade(x-a),fade(y-b),fade(z-c)
 -- Same trilinear interpolation, same operation order; avoid seven
 -- Lua calls for every exact geographic noise sample.
 -- Integer lattice: component sums remain exactly representable and
 -- modular addition yields the same corner hashes as hash3 individually.
 local n=lattice_base(a,b,c,s)
 local p,q=lattice_hash(n),lattice_hash((n+13007)%65521)
 local r,t=lattice_hash((n+19309)%65521),lattice_hash((n+32316)%65521)
 local e,f=p+(q-p)*u,r+(t-r)*u
 local v1=e+(f-e)*v
 n=(n+18913)%65521
 p,q=lattice_hash(n),lattice_hash((n+13007)%65521)
 r,t=lattice_hash((n+19309)%65521),lattice_hash((n+32316)%65521)
 e,f=p+(q-p)*u,r+(t-r)*u
 local v2=e+(f-e)*v
 return v1+(v2-v1)*w
end
local function cube(face,u,v)
 local x,y,z
 if face==1 then x,y,z=u,v,1
 elseif face==2 then x,y,z=-u,v,-1
 elseif face==3 then x,y,z=1,v,-u
 elseif face==4 then x,y,z=-1,v,u
 elseif face==5 then x,y,z=u,1,-v
 else x,y,z=u,-1,v end
 local n=1/sqrt(x*x+y*y+z*z)
 return x*n,y*n,z*n
end
local function tri_blend(a,b,t)
 return mix(a[1],b[1],t),mix(a[2],b[2],t),mix(a[3],b[3],t)
end
local palette={
 deep={.017,.157,.29},shelf={.043,.665,.605},blue={.031,.312,.52},
 steppe={.49,.665,.18},wood={.087,.463,.113},canopy={.401,.721,.18},
 dune={.59,.357,.141},ochre={.824,.587,.245},stone={.37,.445,.495},shale={.24,.32,.38},
 snow={.94,.931,.854},ice={.66,.794,.85},foam={.34,.66,.637},beach={.64,.52,.33}
}
local known={[87867631]="temperate",[104729]="dry",[97]="ice",[216579572]="volcanic"}
local families={"temperate","dry","ice","volcanic"}
function M.kind(seed) return known[seed] or families[1+(seed%4)] end
function M.palette(kind,h,n2,n3,n4,u,v)
 if kind=="dry" then
  local lo,hi={.46,.209,.093},{.92,.641,.285}
  local basin=clamp((h-.15)*.59+n2*.43+n3*.18,0,1)
  local r,g,b=tri_blend(lo,hi,basin)
  if n4>.71 and h<.42 then r,g,b=mix(r,.76,.35),mix(g,.63,.35),mix(b,.46,.35) end
  return r,g,b
 elseif kind=="ice" then
  local lo,hi={.163,.517,.729},{.92,.971,.985}
  local fracture=clamp((abs(n2-.48)*1.6+n3*.75-.25)*1.7,0,1)
  return tri_blend(lo,hi,fracture)
 elseif kind=="volcanic" then
  local lo,hi={.135,.083,.148},{.57,.356,.267}
  local r,g,b=tri_blend(lo,hi,n3*.63+clamp(h-.12,0,.35))
  local molten=h<.16 and abs(n2-.50)<.031 and n4>.46
  if molten then return .89+.10*n4,.24+.34*n3,.035 end
  return r,g,b
 end
end
local function impacts(seed)
 local out={}
 for i=1,36 do
  local t=(i+hash3(i,2,7,seed)*.72)/37
  local y=1-2*t
  local a=i*2.399963+(seed%801)*.02
  local rad=sqrt(1-y*y)
  local width=.041+hash3(i,4,3,seed)^2*.133
  out[i]={sin(a)*rad,y,cos(a)*rad,width,width*width*1.52}
 end
 return out
end
local function field(seed,world)
 local w=world or E.WorldGen.generate(seed)
 local kind=world and "temperate" or M.kind(seed)
 local craters=kind=="dry" and impacts(seed) or nil
 local m=w.planet.map
 local function lonlat(x,y,z)
  local lon=math.atan2(x,z)
  return fract(lon/tau+.5),.5-math.asin(clamp(y,-1,1))/math.pi
 end
 local salt=seed%65521
 local function mean(r)return r.climate_mean_temperature or r.temperature end
 local function mean4(a,b,c,d,sx,sy)
  local left,right=a+(b-a)*sx,c+(d-c)*sx
  return left+(right-left)*sy
 end
 local function sample(x,y,z,height_only)
  local u,v=lonlat(x,y,z)
  local mx,my=u*m.width-.5,v*m.height-.5
  local ix,iy=floor(mx),floor(my)
  local sx,sy=mx-ix,my-iy
  local top=clamp(iy,0,m.height-1)*m.width
  local bottom=clamp(iy+1,0,m.height-1)*m.width
  local left,right=ix%m.width+1,(ix+1)%m.width+1
  local a,b,c,d=m.regions[top+left],m.regions[top+right],m.regions[bottom+left],m.regions[bottom+right]
  local base=mean4(a.elevation,b.elevation,c.elevation,d.elevation,sx,sy)-(a.ocean_threshold or .43)
  local wet,temp,annual
  if not height_only or kind~="temperate" then
   wet=mean4(a.moisture,b.moisture,c.moisture,d.moisture,sx,sy)
   temp=mean4(a.temperature,b.temperature,c.temperature,d.temperature,sx,sy)
   annual=mean4(mean(a),mean(b),mean(c),mean(d),sx,sy)
  end
  local n1=noise(x*17+2.4,y*17-4,z*17+2,salt)
  local n2=noise(x*33,y*33,z*33,salt+113)
  local n3=noise(x*69,y*69,z*69,salt+199)
  local n4=noise(x*123,y*123,z*123,salt+251)
  local coast=(n1-.5)*.117+(n2-.5)*.065+(n3-.5)*.033+(n4-.5)*.019
  local h=base+coast
  if height_only and kind=="temperate" then return h end
  if kind=="dry" then
   h=.20+base*.38+coast*.39+.041*(n2-.5)
   local floor_color=0
   for _,o in ipairs(craters) do
    local rr=2-2*(x*o[1]+y*o[2]+z*o[3])
    if rr<o[5] then
     local d=sqrt(math.max(0,rr))/o[4]
     local rim=math.exp(-((d-.94)/.145)^2)*o[4]*.66
     local bowl=clamp(1-d*d,0,1)*o[4]*.93
     h=h+rim-bowl
     floor_color=floor_color+rim*3.1-bowl*4.6
    end
   end
   n3=clamp(.24+n3*.49+floor_color,0,1)
   wet,temp=.08+.15*wet,.67+.25*temp
  elseif kind=="ice" then
   local sheets=noise(x*5.2+y*2.8,y*7.9,z*6.9,salt+228)
   local seams=math.exp(-abs(noise(x*13+y*7,z*14,y*15,salt+272)-.50)*22)
   h=.145+base*.16+coast*.19-.037*seams
   n2,n3,n4=.43+seams*.15,clamp(sheets*.83+n3*.13-seams*.26,0,1),.26+n4*.42
   wet,temp=.39+.2*wet,.015+.12*temp
  elseif kind=="volcanic" then
   local centres=noise(x*5.7,y*5.7,z*5.7,salt+397)
   local ring=math.exp(-((centres-.64)/.073)^2)*.23
   local sink=clamp((centres-.63)*2.8,0,.40)
   local channel=noise(x*14+y*7,y*18,z*13, salt+391)
   h=.15+base*.19+coast*.29+ring-sink*.65
   n2,n4=channel,clamp((centres-.45)*2.35,0,1)
   wet,temp=.055+.11*wet,.79+.19*temp
  end
  if kind=="temperate" then temp=Surface.temperature(temp,y,h,w.planet.climate.profile or w.planet.profile or {}) end
  local strike=noise(x*9+y*7+(n1-.50)*1.3,y*8-z*4,z*13+x*4,salt+322)
  local ridge=math.exp(-abs(strike-.5)*12.5)*(.47+.53*n2)
  return h,wet,temp,n1,n2,n3,n4,ridge,u,v,annual
 end
 return w,sample
end
M.field=field
local function look(seed,w,sample,checkpoint)
 local best=-1
 local land_score=0
 local yaw,pitch=0,.34
 for j=0,23 do
  local a=j/24*tau
  local count,change,bestprev=0,0,{}
  for k=-3,3 do
   local y=.34+k*.19
   local prev
   for f=-3,3 do
    local h=sample(sin(a+f*.23)*cos(y),sin(y),cos(a+f*.23)*cos(y))
    if h>0 then count=count+1 end
    local land=h>0
    if prev~=nil and prev~=land then change=change+1 end
    if bestprev[f]~=nil and bestprev[f]~=land then change=change+1 end
    prev,bestprev[f]=land,land
   end
  end
  local score=1-abs(count/49-.61)+change*.034
  if score>best then best=score; yaw=a;land_score=count/49 end
  if checkpoint then checkpoint() end
 end
 return yaw,pitch,land_score
end
function M.portrait_height_sampler(seed,snapshot)
 assert(snapshot)
 local _,sample=field(seed,snapshot)
 return function(x,y,z) return sample(x,y,z,true) end
end
function M.portrait_pose(seed,snapshot,checkpoint)
 local w,sample=field(seed,snapshot)
 return look(seed,w,function(x,y,z)return sample(x,y,z,true)end,checkpoint)
end
local function color(h,wet,temp,n1,n2,n3,n4,ridge,x,y,z,seed,frost,grade,pigment_grade)
 local p=palette
 if h<=0 then
  -- Keep the orbit-scale shelf close to land. Broad patches of turquoise
  -- in open water make tiny islands and the actual shoreline harder to read.
  local coast=clamp((h+.07)/.07,0,1)
  local rip=sin(y*110+x*27+z*23+(n2-.5)*5)*.028
  local r,g,b=tri_blend(p.deep,p.blue,.18+n1*.34)
  r,g,b=mix(r,p.shelf[1],coast^2),mix(g,p.shelf[2],coast^2),mix(b,p.shelf[3],coast^2)
  local m=.94+.12*n3+rip*(.25+.75*coast)
  r,g,b=r*m,g*m,b*m
  if h>-.012 and n3>.41 then r,g,b=mix(r,p.foam[1],.31),mix(g,p.foam[2],.31),mix(b,p.foam[3],.31) end
  local ice=frost
  if ice>.08 then
   local ice_light=.86+.28*n3+rip
   return mix(r,p.ice[1]*ice_light,ice),mix(g,p.ice[2]*ice_light,ice),mix(b,p.ice[3]*ice_light,ice),ice
  end
  return r,g,b,0
 end
 local desert=Surface.aridity(wet,temp)
 local green=clamp((wet-.39)*2.7+(n1-.5)*.42,0,1)
 local r,g,b=tri_blend(p.steppe,p.wood,green)
 local forestPatch=clamp((n3-.38)*1.4,0,.62)
 r,g,b=mix(r,p.canopy[1],forestPatch),mix(g,p.canopy[2],forestPatch),mix(b,p.canopy[3],forestPatch)
 local dr,dg,db=tri_blend(p.dune,p.ochre,clamp(n2*.82+n4*.25,0,1))
 r,g,b=mix(r,dr,desert),mix(g,dg,desert),mix(b,db,desert)
 local rock
 if grade then
  -- Optical exposure from the actual signed-height gradient; do not
  -- paint the strike/ridge isocontour as a mountain ring on the surface.
  local height=clamp((h-.065)/.24,0,1)
  rock=clamp((h-.18)*1.55+grade*.51*height+(n2-.49)*.12,0,.90)
 else rock=clamp((h-.19)*1.74+(ridge-.32)*1.22+(n2-.49)*.27,0,.91) end
 local rr,rg,rb=tri_blend(p.shale,p.stone,.25+.58*n4)
 r,g,b=mix(r,rr,rock),mix(g,rg,rock),mix(b,rb,rock)
 r,g,b=Pigment.apply(r,g,b,h,wet,temp,frost,pigment_grade)
 local snow=frost
 r,g,b=mix(r,p.snow[1],snow),mix(g,p.snow[2],snow),mix(b,p.snow[3],snow)
 if h<.019 and temp>.4 then
  local f=(.019-h)*27; r,g,b=mix(r,p.beach[1],f),mix(g,p.beach[2],f),mix(b,p.beach[3],f)
 end
 local val=.87+.23*n4+.07*(n2-.5)
 return r*val,g*val,b*val,.23+snow*.54
end
-- Annual material samples use the same height/climate source and palette
-- as the mesh. Material relief must not alter signed coastline geometry.
function M.material_sampler(seed,snapshot)
 local _,sample=field(seed,snapshot)
 return function(x,y,z,grade)
  local h,wet,temp,n1,n2,n3,n4,ridge,_,_,annual=sample(x,y,z)
  local frost=Surface.cover(h,wet,temp,annual,n2,ridge)
  local r,g,b,a=color(h,wet,temp,n1,n2,mix(.5,n3,.85),mix(.5,n4,.74),mix(.49,ridge,.65),x,y,z,seed,frost,nil,grade)
  return r,g,b,a,h
 end
end
-- Return real sample fields, separate from the legacy orbit palette.
-- The visual normal map uses h only, never the decorative ridge.
function M.relief_material_sampler(seed,snapshot)
 local _,sample=field(seed,snapshot)
 return function(x,y,z)
  local h,wet,temp,n1,n2,n3,n4,ridge,_,_,annual=sample(x,y,z)
  local frost=Surface.cover(h,wet,temp,annual,n2,ridge)
  return h,wet,temp,n1,n2,n3,n4,ridge,frost
 end,
 function(h,wet,temp,n1,n2,n3,n4,ridge,frost,x,y,z,grade,field_only)
  local rock_grade=grade
  if field_only then rock_grade=nil end
  return color(h,wet,temp,n1,n2,mix(.5,n3,.85),mix(.5,n4,.74),mix(.49,ridge,.65),x,y,z,seed,frost,rock_grade,grade)
 end
end
function M.generate(seed,world,quick,previous,legacy)
 local w,measure=field(seed,world)
 local n=quick and 40 or M.RES
 local yaw,pitch,face_land
 if previous then yaw,pitch,face_land=previous.yaw,previous.pitch,previous.face_land
 else yaw,pitch,face_land=look(seed,w,measure) end
 local function tick(row) if world and row%6==0 then coroutine.yield() end end
 local faces={}
 local heights=world and not quick and not legacy and {} or nil
 local points=0
 local kind=world and "temperate" or M.kind(seed)
 local function rad(x,y,z)
  local h,wet,temp,n1,n2,n3,n4,ridge,_,_,annual=measure(x,y,z)
  local frost=Surface.cover(h,wet,temp,annual,n2,ridge)
  local rock=clamp(h-.045,0,.48)*(1.12+ridge*5.48)
  local rise=h>0 and (floor((h*3.1+rock*3.65)*2.5+.5)*.40+.12) or 0
  local r,g,b,a=color(h,wet,temp,n1,n2,mix(.5,n3,.50),mix(.5,n4,.30),mix(.49,ridge,.65),x,y,z,seed,frost)
  if kind~="temperate" then
   r,g,b=M.palette(kind,h,n2,n3,n4,x,y)
   a=kind=="ice" and .73 or .25
  end
  return 100+rise,r,g,b,a,h>0,h
 end
 for f=1,6 do
  local grid={};faces[f]=grid
  local signed
  if heights then signed={};heights[f]=signed end
  for j=-1,n do
   for i=-1,n do
    local x,y,z=cube(f,(i+.5)*2/n-1,(j+.5)*2/n-1)
    local r,red,green,blue,a,land,h=rad(x,y,z)
    local k=(j+1)*(n+2)+i+2
    grid[k]={r,red,green,blue,a,x,y,z,land}
    if signed then signed[k]=h end
    if j>=0 and j<n and i>=0 and i<n then
     if land then points=points+1 end
    end
   end
   tick(j)
  end
 end
 local shore,coast_profile,clock,seams
 if heights then
  if sys and sys.get_config_int("eon.android_probe",0)==1 then clock=require("socket").gettime end
  shore,coast_profile=CoastCut.prepare(faces,heights,n,rad,cube,function(j)
   if j%2==0 then coroutine.yield() end
  end,clock)
  heights=nil
  seams={}
  for f=1,6 do
   local edge={}
   seams[f]=edge
   local function check(i,j)
    local of,oi,oj=CoastCut.across_face(cube,n,f,i,j)
    local k=(j+1)*(n+2)+i+2
    local ok=(oj+1)*(n+2)+oi+2
    if shore[of][ok] then edge[k]=100 end
   end
   for i=0,n-1 do check(-1,i);check(n,i);check(i,-1);check(i,n) end
   coroutine.yield()
  end
 end
 local function rings(g,c,e,k)
  local left,right,lower,upper=k-1,k+1,k-n-2,k+n+2
  local l,r,lo,hi=g[left][1],g[right][1],g[lower][1],g[upper][1]
  if c then
   l=(c[left] and 100) or e[left] or l
   r=(c[right] and 100) or e[right] or r
   lo=(c[lower] and 100) or e[lower] or lo
   hi=(c[upper] and 100) or e[upper] or hi
  end
  return l,r,lo,hi
 end
 local sidecount=0
 for f=1,6 do
  local g=faces[f]
  local c,e=shore and shore[f],seams and seams[f]
  for j=0,n-1 do for i=0,n-1 do
   local k=(j+1)*(n+2)+i+2
   local a=c and c[k] and 100 or g[k][1]
   local l,r,lo,hi
   if c then l,r,lo,hi=rings(g,c,e,k)
   else l,r,lo,hi=g[k-1][1],g[k+1][1],g[k-n-2][1],g[k+n+2][1] end
   if a>l then sidecount=sidecount+1 end
   if a>r then sidecount=sidecount+1 end
   if a>lo then sidecount=sidecount+1 end
   if a>hi then sidecount=sidecount+1 end
  end; tick(j) end
 end
 local count=(6*n*n+sidecount)*6+(coast_profile and coast_profile.extra or 0)
 local data=buffer.create(count,{{name=hash("position"),type=buffer.VALUE_TYPE_FLOAT32,count=3},
  {name=hash("color"),type=buffer.VALUE_TYPE_FLOAT32,count=4}})
 local pos,col=buffer.get_stream(data,"position"),buffer.get_stream(data,"color")
 local index=0
 local function vertex(p,r,a,bright)
  local s,t=index*3,index*4
  pos[s+1],pos[s+2],pos[s+3]=p[1]*r,p[2]*r,p[3]*r
  col[t+1],col[t+2],col[t+3],col[t+4]=a[2]*bright,a[3]*bright,a[4]*bright,a[5]
  index=index+1
 end
 -- The second triangle starts with two complete vertices already written
 -- by the first. Defold buffer offsets count elements from zero.
 local function repeat_first_third()
  buffer.copy_buffer(data,index,data,index-3,1)
  buffer.copy_buffer(data,index+1,data,index-1,1)
  index=index+2
 end
 local function band(a,b,low,top,color)
  vertex(a,low,color,.74);vertex(b,low,color,.74);vertex(b,top,color,.91)
  repeat_first_third();vertex(a,top,color,.91)
 end
 -- Only two rows of cube corners are used by the emitter. Reuse
 -- their positions across rows and faces; the buffer copies each vertex.
 local upper,lower={},{}
 for i=1,n+1 do upper[i]={};lower[i]={} end
 local function corners(row,f,j)
  local v=j*2/n-1
  for i=0,n do
   local p=row[i+1]
   p[1],p[2],p[3]=cube(f,i*2/n-1,v)
  end
 end
 for f=1,6 do
  local g=faces[f]
  local c,e=shore and shore[f],seams and seams[f]
  corners(upper,f,0)
  for j=0,n-1 do
   corners(lower,f,j+1)
   for i=0,n-1 do
   local k=(j+1)*(n+2)+i+2
   local a=g[k]
   local nw,ne,sw,se=upper[i+1],upper[i+2],lower[i+1],lower[i+2]
   local cell=c and c[k]
   local r=cell and 100 or a[1]
   -- Tilt the normal by true neighbouring height without changing planarity.
   local l,ri,lo,hi
   if c then l,ri,lo,hi=rings(g,c,e,k)
   else l,ri,lo,hi=g[k-1][1],g[k+1][1],g[k-n-2][1],g[k+n+2][1] end
   local ux,uy,uz=ne[1]-nw[1],ne[2]-nw[2],ne[3]-nw[3]
   local vx,vy,vz=sw[1]-nw[1],sw[2]-nw[2],sw[3]-nw[3]
   local du,dv=(ri-l)*n*.20,(hi-lo)*n*.20
   local nx,ny,nz=a[6]-ux*du-vx*dv,a[7]-uy*du-vy*dv,a[8]-uz*du-vz*dv
   local lit=clamp(1+(a[6]-nx)*.87-(a[7]-ny)*.66+(a[8]-nz)*.51,.85,1.14)
   if cell then
    local start=clock and clock()
    local parts=CoastCut.fan(cell[1],cell[2],cell[3],cell[4],cell[5])
    if clock then
     local end_clip=clock()
     coast_profile.clip_ms=coast_profile.clip_ms+(end_clip-start)*1000
     start=end_clip
    end
    for _,part in ipairs(parts) do
     local p=part.poly
     local m=part.land and cell.land or cell.water
     for i=2,#p-1 do
      vertex(p[1].p,100,m,1)
      vertex(p[i].p,100,m,1)
      vertex(p[i+1].p,100,m,1)
     end
    end
    if clock then coast_profile.emit_ms=coast_profile.emit_ms+(clock()-start)*1000 end
   else
   vertex(nw,r,a,lit);vertex(ne,r,a,lit);vertex(se,r,a,lit)
   repeat_first_third();vertex(sw,r,a,lit)
   end
   if r>l then band(sw,nw,l,r,a) end
   if r>ri then band(ne,se,ri,r,a) end
   if r>lo then band(nw,ne,lo,r,a) end
   if r>hi then band(se,sw,hi,r,a) end
   end
   upper,lower=lower,upper
   tick(j)
  end
  if shore then shore[f]=nil;seams[f]=nil end
 end
 assert(index==count)
 return data,{vertices=count,tile_count=6*n*n,land=points,kind=M.kind(seed),yaw=yaw,pitch=pitch,face_land=face_land,coast_profile=coast_profile}
end
return M
