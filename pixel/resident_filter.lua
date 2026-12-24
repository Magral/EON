-- Two local population recipes. The counts are scenic, never a census.
local M={}
local cos,sin,pi=math.cos,math.sin,math.pi
local colors={
 {skin={.207,.462,.467},top={.315,.574,.540},dark={.143,.325,.359},rim={.654,.579,.278},fin={.449,.618,.516}},
 {skin={.220,.433,.428},top={.345,.530,.484},dark={.151,.321,.335},rim={.753,.428,.216},fin={.398,.559,.497}}
}
local forms={
 filter_a_risen={tone=1,center={{-1.10,-.04,.10,.12},{-.72,.11,.21,.23},{-.21,.39,.33,.31},{.21,.77,.34,.32},{.58,1.08,.38,.28},{.89,1.04,.19,.15},{1.07,1.00,.035,.038}},tail=-1.52},
 filter_branch_upright={tone=2,center={{-.45,-.04,.18,.18},{-.37,.28,.29,.26},{-.28,.65,.38,.36},{-.13,1.10,.425,.39},{.16,1.56,.49,.33},{.51,1.51,.34,.24},{.74,1.39,.068,.07}},tail=-1.28}
}
function M.draw(body,x,z,tri)
 local f=forms[body]; if not f then return end
 local c=colors[f.tone]; local upright=f.tone==2
 local function p(u,y,v) return {x+u,y,z+v} end
 local function quad(a,b,d,e,col) tri(a,b,d,col);tri(a,d,e,col) end
 local function flange(a,b,d,crease,col)
  tri(a,b,crease,c.top);tri(b,d,crease,col);tri(d,a,crease,c.dark)
 end
 -- Cross-sections lie perpendicular to the curving spine. Each longitudinal
 -- ridge has thickness in all views; tail intersects the water surface (y=0).
 local rings={};local ctr=f.center
 for i,v in ipairs(ctr) do
  local a,b=ctr[math.max(1,i-1)],ctr[math.min(#ctr,i+1)]
  local dx,dy=b[1]-a[1],b[2]-a[2];local len=math.sqrt(dx*dx+dy*dy)
  local ring={};rings[i]=ring
  for j=0,5 do
   local cs,sn=cos(j*pi/3),sin(j*pi/3)
   ring[j+1]=p(v[1]-cs*dy/len*v[4],v[2]+cs*dx/len*v[4],sn*v[3])
  end
  if i>1 then for j=1,6 do local k=j%6+1
   quad(rings[i-1][j],rings[i-1][k],ring[k],ring[j],(j==1 or j==6) and c.top or j==3 and c.dark or c.skin)
  end end
 end
 for j=2,5 do
  tri(rings[1][1],rings[1][j+1],rings[1][j],c.dark)
  tri(rings[#ctr][1],rings[#ctr][j],rings[#ctr][j+1],c.skin)
 end
 for side=-1,1,2 do
  -- Pointed overlapping mantle plates; raised form is thicker with a paired
  -- high/low paddle tail while the long-backed form has a shallow fork.
  for i=2,5 do local v=ctr[i];local a=ctr[i-1];local d=v[3]*side
   flange(p(v[1]+.10,v[2]+.16,d*.55),p(a[1]-.25,v[2]-.10,d*.84),p(v[1]-.12,v[2]-.21,d),p(v[1]-.12,v[2]+.02,d*1.15),c.fin)
  end
  local base=ctr[1]
  flange(p(base[1]+.12,base[2]+.09,.04*side),p(f.tail,upright and .72 or .24,side*(upright and .70 or .57)),
   p(f.tail+.19,-.09,side*.72),p(f.tail+.20,.17,side*.45),c.fin)
 end
 local head=ctr[5];local hx,hy=head[1],head[2]
 for side=-1,1,2 do
  local d=head[3]*side
  flange(p(hx-.066,hy+.145,d*.87),p(hx+.235,hy+.111,d*.78),p(hx+.095,hy-.018,d*1.04),
    p(hx+.083,hy+.079,d*1.08),c.rim)
  tri(p(hx+.052,hy+.096,d*1.096),p(hx+.103,hy+.108,d*1.09),p(hx+.101,hy+.045,d*1.10),{.10,.095,.073})
  for j=0,3 do local px=hx+.078+j*.082
   tri(p(px,hy-.157,d*.72),p(px+.067,hy-.147,d*.71),p(px+.008,hy-.34-(j%2)*.045,d*.68),{.796,.742,.570})
  end
 end
 -- Two distinct empty prehensile fins, each ending in an open split; neither
 -- legs, a humanoid stance nor a suggestion of a personal profession.
 for side=-1,1,2 do
  local high=side==-1
  local ax=upright and .06 or .39;local yy=hy-(high and .32 or .64)
  local length=high and .90 or 1.03;local near=side*.30
  local path={{ax,yy,near,.105},{ax+.29,yy-.20,near*1.19,.084},
   {ax+.65,yy-.13,near*1.55,.062},{ax+length,yy+(high and .23 or -.03),near*1.62,.054}}
  local old
  for i,q in ipairs(path) do
   local a={p(q[1],q[2]+q[4],q[3]),p(q[1],q[2]-q[4]*.66,q[3]+q[4]),p(q[1],q[2]-q[4]*.66,q[3]-q[4])}
   if old then for j=1,3 do local k=j%3+1;quad(old[j],old[k],a[k],a[j],j==1 and c.fin or c.skin) end end;old=a
  end
  local q=path[4]
  for sign=-1,1,2 do
   flange(p(q[1],q[2],q[3]),p(q[1]+.18,q[2]+sign*.14,q[3]),p(q[1]+.36,q[2]+sign*.088,q[3]),p(q[1]+.167,q[2]+sign*.075,q[3]+.07),c.rim)
  end
 end
end

-- Swimmer rests in front of one *drawn* module, not at a random ocean pixel.
-- Keep it off shells and their actual rendered links, require a broad area of
-- uncovered water below and beside the body. Prefer the side facing the
-- orthographic ground camera, never a visual substitute for a frozen site.
function M.locate(nodes,bridges,bed)
 if #nodes==0 then return end
 local ordered={};for i,v in ipairs(nodes) do ordered[i]=v end
 table.sort(ordered,function(a,b)return a.z>b.z or a.z==b.z and a.i<b.i end)
 local function space(x,z)
  for _,n in ipairs(nodes) do
   if (x-n.x)^2+(z-n.z)^2<(n.r+1.97)^2 then return false end
   if n.z>z and n.z<z+5 and math.abs(n.x-x)<n.r+1.95 then return false end
  end
  for _,line in ipairs(bridges) do
   local a,b=line[1],line[2];local dx,dz=b.x-a.x,b.z-a.z
   local t=math.max(0,math.min(1,((x-a.x)*dx+(z-a.z)*dz)/(dx*dx+dz*dz)))
   if (x-a.x-dx*t)^2+(z-a.z-dz*t)^2<2.22^2 then return false end
  end
  return true
 end
 local reads=0
 local function open(x,z)
  if reads>=672 then return false end
  reads=reads+1
  local y,tree,_,_,ice,_,h=bed(x,z)
  -- Signed height is the same terrain model's shoal indicator, not metres.
  return y==0 and not tree and type(ice)=="number" and ice<=.02 and type(h)=="number" and h<=-.012
 end
 for _,n in ipairs(ordered) do for _,dir in ipairs({0,.52,-.52,1.03,-1.03}) do
  local distance=n.r+2.35;local x,z=n.x+sin(dir)*distance,n.z+cos(dir)*distance
  if space(x,z) then
   local ok=true
   for i=-3,3 do for j=-2,2 do
    if not open(x+i*.64,z+j*.50) then ok=false;break end
   end;if not ok then break end end
   -- Avoid a head at water level being hidden behind a sloping shore or ice.
   if ok then for k=1,4 do for i=-1,1 do
    if not open(x+i*1.15,z+1+k*.72) then ok=false;break end
   end;if not ok then break end end end
   if ok then return x,z end
  end
 end end
end
return M
