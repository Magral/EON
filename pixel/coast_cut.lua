-- Exact h=0 split of the piecewise-linear coast field.
-- Both polygons share the same intersection position but never their colors.
local M={}
local function cut(a,b)
 -- Positive-first order makes the boundary vertex identical on both
 -- triangles, including neighbors whose shared edge has reversed winding.
 if a.h<=0 then a,b=b,a end
 local t=a.h/(a.h-b.h)
 return {p={a.p[1]+(b.p[1]-a.p[1])*t,a.p[2]+(b.p[2]-a.p[2])*t,a.p[3]+(b.p[3]-a.p[3])*t},h=0,r=100}
end
function M.side(a,b,c,land)
 local poly={}
 local function edge(u,v)
  local source=(u.h>0)==land
  local target=(v.h>0)==land
  if source then poly[#poly+1]=u end
  if source~=target then poly[#poly+1]=cut(u,v) end
 end
 edge(a,b);edge(b,c);edge(c,a)
 return poly
end
function M.fan(center,nw,ne,se,sw)
 local out,n={},0
 local ring={nw,ne,se,sw}
 for i=1,4 do
  local a,b=ring[i],ring[i%4+1]
  for parity=0,1 do
   local land=parity==1
   local poly=M.side(center,a,b,land)
   if #poly>=3 then
    out[#out+1]={poly=poly,land=land}
    n=n+3*(#poly-2)
   end
  end
 end
 return out,n
end
-- A ghost ring sample on one face may not have the same raised rim as the
-- actual neighboring cell. Resolve that cell when the shore crosses a seam.
function M.across_face(cube,n,face,i,j)
 if i>=0 and i<n and j>=0 and j<n then return face,i,j end
 local x,y,z=cube(face,(i+.5)*2/n-1,(j+.5)*2/n-1)
 local ax,ay,az=math.abs(x),math.abs(y),math.abs(z)
 local f,u,v
 if ax>ay and ax>az then
  f=x>0 and 3 or 4;u=-z/x;v=y/ax
 elseif ay>ax and ay>az then
  f=y>0 and 5 or 6;u=x/ay;v=-z/y
 else
  f=z>0 and 1 or 2;u=x/z;v=y/az
 end
 local function cell(a)return math.max(0,math.min(n-1,math.floor((a+1)*n*.5))) end
 return f,cell(u),cell(v)
end

function M.vertex_count(center,nw,ne,se,sw)
 local ring={nw,ne,se,sw}
 local base=center.h>0 and 1 or 0
 local total=0
 for i=1,4 do
  local a,b=ring[i],ring[i%4+1]
  local positive=base+(a.h>0 and 1 or 0)+(b.h>0 and 1 or 0)
  total=total+((positive==0 or positive==3) and 3 or 9)
 end
 return total
end

function M.prepare(faces,heights,n,rad,cube,tick,clock)
 local all={}
 local info={cells=0,extra=0,samples=0,sample_ms=0,clip_ms=0,emit_ms=0}
 local stride=n+2
 local function knot(p,paint,h)return {p=p,paint=paint,h=h} end
 for f=1,6 do
  local h,g=heights[f],faces[f]
  local cached,cells={},{}
  all[f]=cells
  local function at(i,j)
   local k=j*(n+1)+i+1
   local c=cached[k]
   if c then return c end
   local x,y,z=cube(f,i*2/n-1,j*2/n-1)
   local start=clock and clock()
   local r,red,green,blue,a,_,h=rad(x,y,z)
   if clock then info.sample_ms=info.sample_ms+(clock()-start)*1000 end
   info.samples=info.samples+1
   c=knot({x,y,z},{r,red,green,blue,a},h)
   cached[k]=c
   return c
  end
  for j=0,n-1 do
   for i=0,n-1 do
    local k=(j+1)*stride+i+2
    -- Only a defensively broad strip requires four true corner samples.
    if math.abs(h[k])<.10 then
     local nw,ne,se,sw=at(i,j),at(i+1,j),at(i+1,j+1),at(i,j+1)
     local lo=math.min(h[k],nw.h,ne.h,se.h,sw.h)
     local hi=math.max(h[k],nw.h,ne.h,se.h,sw.h)
     if lo<=0 and hi>0 then
      local start=clock and clock()
      local a=g[k]
      local c=knot({a[6],a[7],a[8]},a,h[k])
      local count=M.vertex_count(c,nw,ne,se,sw)
      local land,water
      for _,v in ipairs({c,nw,ne,se,sw}) do
       if v.h>0 then land=land or v.paint else water=water or v.paint end
      end
      cells[k]={c,nw,ne,se,sw,land=land,water=water}
      info.cells,info.extra=info.cells+1,info.extra+count-6
      if clock then info.clip_ms=info.clip_ms+(clock()-start)*1000 end
     end
    end
   end
   tick(j)
  end
 end
 return all,info
end
return M
