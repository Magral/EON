local Tiles=require "pixel.tiles"
local Surface=require "pixel.surface_climate"
local M={STEP=.648,SCALE=.00120,N=145}
local clamp=function(x,a,b)return math.max(a,math.min(b,x))end
local floor,sqrt,sin,abs=math.floor,math.sqrt,math.sin,math.abs
local function mix(a,b,t)return a+(b-a)*t end
local function color(a,b,t) return {mix(a[1],b[1],t),mix(a[2],b[2],t),mix(a[3],b[3],t)} end
local function shade(a,m)return {clamp(a[1]*m,0,1),clamp(a[2]*m,0,1),clamp(a[3]*m,0,1)}end
-- Snow blankets neighbouring shallow steps. Keep the facet and its
-- collision/bed height, but let its light follow the continuous slope.
-- A true ledge, rock/snow edge or shoreline keeps the stock face.
local function snow_step(a,b,drop)
 if drop>.70 or a[8]<=.62 or b[8]<=.62 or b[1]<=0 then return 0 end
 local raw=abs(a[9]-b[9])
 return clamp((math.min(a[8],b[8])-.62)/.22,0,1)*clamp((.59-raw)/.29,0,1)
  *clamp((.90-drop)/.53,0,1)
end
local function face(c,base,drop,slope,soften,a,b,snow_slope)
 -- Real escarpments retain shadow; tiny quantization steps are not cliffs.
 if soften then base=mix(1+slope-.065,base,clamp((drop-.30)/1.44,0,1)) end
 if snow_slope then
  local weight=snow_step(a,b,drop)
  if weight>0 then base=mix(base,1+snow_slope-.033-drop*.047,weight) end
 end
 return shade(c,base)
end
local function r(i,j,k)
 local x=(i*18679+j*24281+k*971)%65521
 return (x*(x+19783)%65521)/65521
end
local function unit(x,y,z)local t=1/sqrt(x*x+y*y+z*z);return x*t,y*t,z*t end
local function basis(d)
 local rx,_,rz=unit(d.z,0,-d.x)
 local nx,ny,nz=d.y*rz,d.z*rx-d.x*rz,-d.y*rx
 return rx,rz,nx,ny,nz
end
local c_ocean,c_shallow,c_foam={.012,.246,.396},{.017,.648,.612},{.43,.81,.74}
local c_shelf,c_sand,c_shingle={.066,.512,.522},{.858,.686,.389},{.381,.391,.349}
local c_pine,c_grass,c_dry={.105,.513,.117},{.487,.764,.161},{.863,.568,.249}
local c_leafshade,c_leaflight,c_duff={.066,.311,.176},{.450,.630,.191},{.468,.383,.169}
local c_rock,c_snow,c_ice={.493,.446,.379},{.911,.938,.906},{.431,.741,.853}
M.SIZE=M.N*M.STEP
-- Mesh cells start one step past the symmetric logical window boundary.
-- Use the actual footprint for height lookup; keep the window centered.
function M.chunk_at(x)
 return floor((x-M.STEP+M.STEP*1e-8)/M.SIZE+.5)
end
function M.context(seed,d,snapshot)
 local _,sample=Tiles.field(seed,snapshot)
 local smooth_ground=sys and sys.get_config_int and sys.get_config_int("eon.experimental_continuous_ground",0)==1
 return {continuous_ground=smooth_ground,live_climate=snapshot~=nil,seed=seed,kind=snapshot and "temperate" or Tiles.kind(seed),dir=d,sample=sample,cache={},cached=0}
end
function M.direction(ctx,x,z)
 local d=ctx.dir
 local rx,rz,nx,ny,nz=basis(d)
 local t=M.SCALE
 local a,b,c=unit(d.x+(x*rx-z*nx)*t,d.y-z*ny*t,d.z+(x*rz-z*nz)*t)
 return vmath.vector3(a,b,c)
end
function M.coordinates(ctx,x,y,z)
 local d=ctx.dir
 local dot=x*d.x+y*d.y+z*d.z
 if dot<=.001 then return nil end
 local rx,rz,nx,ny,nz=basis(d)
 return (x*rx+z*rz)/(dot*M.SCALE),-(x*nx+y*ny+z*nz)/(dot*M.SCALE)
end
function M.chunk(ctx,cx,cz)
 local mesh_frustum=ctx.want_bounds
 local seed,d,sample,kind=ctx.seed,ctx.dir,ctx.sample,ctx.kind
 local rx,rz,nx,ny,nz=basis(d)
 local cool,wet,land,forest=0,0,0,0
 local dt=M.STEP
 local cols,rows=M.N,M.N
 local ix,iz=cx*cols,cz*rows
 local x0,z0=(ix-cols*.5)*dt,(iz-rows*.5)*dt
 -- LuaJIT builds with Lua 5.2 compatibility return (main_thread,true)
 -- on the main thread; Lua 5.1 returns nil. Only suspend actual workers.
 local function tick()
  local thread,is_main=coroutine.running()
  if thread and not is_main and (not coroutine.isyieldable or coroutine.isyieldable()) then coroutine.yield() end
 end
 local function angular(x,z)
  local scale=M.SCALE
  return unit(d.x+(x*rx-z*nx)*scale,d.y-z*ny*scale,d.z+(x*rz-z*nz)*scale)
 end
 if ctx.cached>14000 then ctx.cache={};ctx.cached=0 end
 local pitch=4
 local function coarse(i,j)
  local k=i..":"..j
  local c=ctx.cache[k]
  if not c then
   local a,b,z=angular((i*pitch-cols*.5)*dt,(j*pitch-rows*.5)*dt)
   c={sample(a,b,z)}
   ctx.cache[k]=c;ctx.cached=ctx.cached+1
  end
  return c
 end
 local function relief_height(c)
  return c[1]*79+c[8]*23*clamp((c[1]-.095)*3.1,0,1)
 end
 local slopes={}
 local function slope_at(i,j,c)
  local v=slopes[c]
  if not v then
   -- Central differences, then interpolate vertex normals; a derivative
   -- taken within just one coarse quad turns its edges into hard stripes.
   local factor=.5/(dt*pitch)
   v={(relief_height(coarse(i+1,j))-relief_height(coarse(i-1,j)))*factor,
      (relief_height(coarse(i,j+1))-relief_height(coarse(i,j-1)))*factor}
   slopes[c]=v
  end
  return v
 end
 local function measure(x,z,i,j)
  local a,b,c=angular(x,z)
  local bi,bj=floor(i/pitch),floor(j/pitch)
  local u,v=i/pitch-bi,j/pitch-bj
  local nw,ne,sw,se=coarse(bi,bj),coarse(bi+1,bj),coarse(bi,bj+1),coarse(bi+1,bj+1)
  local U,V,W,Z=(1-u)*(1-v),u*(1-v),(1-u)*v,u*v
  local function at(k)return nw[k]*U+ne[k]*V+sw[k]*W+se[k]*Z end
  local h,m,t,n1,n2,n3,n4,chain=at(1),at(2),at(3),at(4),at(5),at(6),at(7),at(8)
  local fine=r(i,j,7)-.5
  local grain=(r(floor(i*.3),floor(j*.3),8)-.5)*.49
  local crest=clamp((h-.095)*3.1,0,1)
  local peak=(h*79+chain*23*crest)
  local relief=peak+(fine*.22+grain*.44)*clamp(h*25,0,1)
  local y=h>0 and math.max(.45,floor((relief+.30)*3)/3) or 0
  local var=r(i,j,11)
  local ice=Surface.cover(h,m,t,at(11),n2,chain)
  local dhx=(ne[1]-nw[1])*(1-v)+(se[1]-sw[1])*v
  local dhz=(sw[1]-nw[1])*(1-u)+(se[1]-ne[1])*u
  local grade=clamp(sqrt(dhx*dhx+dhz*dhz)*160,0,1)
  local base
  if kind~="temperate" then
   local rr,gg,bb=Tiles.palette(kind,h,n2,n3,n4,a,b)
   return {y,shade({rr,gg,bb},.90+.15*var),h,m,t,var,crest,ice}
  end
  if h>0 then
   local green=clamp((m-.30)*1.44+n3*.36,0,1)
   base=color(c_grass,c_pine,green)
   -- The broad patches belong to the ground, not to the pixel noise. They
   -- remain in the same place across chunk boundaries and camera flights.
   local gap=clamp(.24+.27*sin(x*.073+z*.051)+.22*sin(z*.108-x*.022),0,.64)
   base=color(base,c_duff,gap*clamp((t-.35)*1.5,0,.68))
   base=color(base,c_dry,Surface.aridity(m,t))
   local stone=clamp(crest*.54+chain*crest*.61,0,1)
   base=color(base,c_rock,stone)
   local snow=ice
   base=color(base,c_snow,snow)
   if h<.023 and ice<.28 then
    -- Sand follows broad low shelves; abrupt shores read as dark shingle.
    local beach=clamp((.023-h)/.023,0,1)*(.73+.20*n3)
    base=color(base,color(c_sand,c_shingle,grade*.91),beach)
   end
   local light=.86+.13*var+.09*n4
   if ctx.live_climate and h>.008 and ice<.70 then
    -- Inland living cover: cool sparse steppe is straw and sage, not the
    -- brilliant green of a warm wet canopy. Colour only; retain every
    -- terraced height, shoreline, plant root and vertex.
    -- The inland palette must fade into the existing nearshore material.
    local living=clamp((1-ice)*(.96-stone)*(1-Surface.aridity(m,t)),0,1)
      *clamp((h-.008)/.038,0,1)
    local humidity=clamp((m-.32)/.44,0,1)
    local growing=clamp((t-.30)/.44,0,1)
    local steppe=color({.55,.61,.255},{.38,.60,.25},growing)
    local leaf=color({.235,.393,.235},{.11,.36,.19},growing)
    local soil=color(steppe,leaf,humidity)
    local litter=color({.46,.407,.275},{.305,.335,.20},humidity)
    -- Light genuine interpolated slope, even where individual terraces are
    -- shallow. Central differences in the same height field, shared across
    -- chunk borders, not another decorated ridge or noise octave.
    local sl0,sl1,sl2,sl3=slope_at(bi,bj,nw),slope_at(bi+1,bj,ne),
      slope_at(bi,bj+1,sw),slope_at(bi+1,bj+1,se)
    local gx=sl0[1]*U+sl1[1]*V+sl2[1]*W+sl3[1]*Z
    local gz=sl0[2]*U+sl1[2]*V+sl2[2]*W+sl3[2]*Z
    local norm=1/sqrt(1+gx*gx+gz*gz)
    local sun=clamp((.72+gx*.62-gz*.53)*norm,0,1)
    local exposure=clamp((1-norm)*1.48+(.57-n3)*.65,0,.68)
    soil=color(soil,litter,exposure)
    base=color(base,soil,living*.88)
    light=mix(light,.62+sun*.47+.025*(var-.5),living)
   elseif not ctx.live_climate and h>=.027 and ice<.70 then
    -- Connected swaths of damp understory and clearer, warmer ground.
    -- World coordinates keep this pattern coherent across streamed chunks.
    local warp=sin(z*.134+x*.067+n2*4.2)
    local belt=.55*sin(x*.124-z*.22+1.6*warp)+.45*sin(z*.153+x*.078+n3*4.1)
    local grass=clamp((1-ice)*(.96-stone)*(1-Surface.aridity(m,t)),0,1)
    local duff=clamp((belt+.18)*1.12,0,.79)*grass
    local litter=color({.118,.321,.132},c_duff,clamp((t-.36)*1.38+grade*.26,0,1))
    base=color(base,litter,duff*.53)
    light=.943+.034*var+.052*n4+.037*belt*grass
   end
   local dry=clamp((.36-m)*8,0,.92)*clamp((h-.095)*7,0,1)*(1-clamp(ice*2.7,0,1))
   if dry>0 then
    local sl0,sl1,sl2,sl3=slope_at(bi,bj,nw),slope_at(bi+1,bj,ne),
      slope_at(bi,bj+1,sw),slope_at(bi+1,bj+1,se)
    local gx=sl0[1]*U+sl1[1]*V+sl2[1]*W+sl3[1]*Z
    local gz=sl0[2]*U+sl1[2]*V+sl2[2]*W+sl3[2]*Z
    local norm=1/sqrt(1+gx*gx+gz*gz)
    local sun=clamp((.72+gx*.53-gz*.44)*norm,0,1)
    local exposure=clamp((1-norm)*1.62,0,.72)
    local vein=sin(x*.039-z*.055+n3*3.7)
    local mineral=color({.461,.376,.326},{.724,.532,.338},clamp(.24+sun*.62+vein*.12,0,1))
    base=color(base,mineral,dry*(.23+exposure*.68))
    light=mix(light,.60+sun*.48+var*.023,dry)
   end
   return {y,shade(base,light),h,m,t,var,crest,ice,peak,ctx.continuous_ground and math.max(.45,relief+.1333333333) or nil}
  end
  -- Displace the *material* only: ledges, wet/dry topology and ice stay put.
  local width=.041+.027*(1-grade)
  local surf=clamp(1+h/width,0,1)
  local shoal=clamp(.24+.27*sin(x*.172+z*.088+n2*4)+.25*sin(z*.213-x*.125),0,.76)
  local shelf=color(c_shallow,c_shelf,shoal*(1-grade*.57))
  base=color(c_ocean,shelf,surf^1.42)
  if ice>0 then base=color(base,c_ice,ice*(.88+.12*n4)) end
  local wave=sin(x*.085-z*.93+n3*7)*.025+sin(x*.146+z*.13)*.017
  return {0,shade(base,.969+.053*var+wave*(1-ice)),h,m,t,var,grade,ice}
 end
 local grid={}
 local max_y=0
 for j=0,rows+1 do
  for i=0,cols+1 do
   local a=measure((ix+i-cols*.5)*dt,(iz+j-rows*.5)*dt,ix+i,iz+j)
   grid[j*(cols+2)+i+1]=a
   if mesh_frustum and a[1]>max_y then max_y=a[1] end
   if i>=1 and i<=cols and j>=1 and j<=rows then
    cool,wet=cool+a[5],wet+a[4]
    if a[3]>0 then land=land+1 end
   end
  end
  if j%9==0 then tick() end
 end
 local function is_tree(a,i,j,x,z)
  return kind=="temperate" and a[1]>2.0 and a[1]<40 and a[8]<.60 and a[4]>.39 and a[5]>.36 and (i+2*j)%4==0
    and r(i,j,9)< clamp(.29+.27*sin(x*.049+z*.039)+.18*sin(z*.079-x*.027),.035,.67)
 end
 local function small_detail(a,i,j,x,z)
  if a[1]<=0 or a[8]>.58 then return 0 end
  local h=a[3]
  local macro=(sin(x*.38+z*.52)+sin(x*.19-z*.20))* .065
  local v=r(i,j,47)
  if kind=="temperate" and h>.095 and a[4]<.36 and a[8]<.25 then
   -- Tendrils of broken strata, not uniformly scattered individual cubes.
   local bend=sin(z*.049+x*.055)
   local seam=sin(x*.106-z*.151+1.6*bend+a[1]*.134)
   local patch=sin(x*.068+z*.088-.8*bend)
   local density=clamp((seam-.42)*1.48,0,1)*clamp((patch+.33)*1.22,0,1)
   if v<density*.12 then return 3 end
  end
  if (h<.027 and v<.066) or (a[7]>.36 and v<.078) then return 1 end
  if kind=="temperate" and a[4]>.31 and a[5]>.32 and v<.135+macro then return 2 end
  return 0
 end
 local function lip(a,l,r,n,b,x,z)
  -- Broken crests on the actual wading shelf, never on a frozen sea.
  if a[1]~=0 or a[3]>=0 or a[8]>=.16 then return false end
  local h=a[3]
  local rise=math.max(abs(l[3]-h),abs(r[3]-h),abs(n[3]-h),abs(b[3]-h))
  return rise>1e-6 and -h<math.min(.007,rise*2.35)
    and sin((h/rise)*1.10+x*.095+z*.14)>-.28
 end
 local heights,canopy,foam={},{},{}
 local broad=0
 local function broad_at(a,i,j,x,z)
  local warm=clamp((a[5]-.46)*2.12,0,.87)
  local wet=clamp((a[4]-.42)*2.9,0,1)
  local grove=.72+.27*sin(x*.064-z*.037)
  return r(i,j,67)<warm*wet*grove
 end
 -- Each corner is shared by the same four world cells, including the
 -- padding at chunk joins. Ease small risers on exposed, dry inland rock.
 -- Keep real ledges, wet meadows and the coastline terraced.
 local corners={}
 local function eligible(a)
  if ctx.continuous_ground then return a[3]>.075 and a[8]<.60 end
  return a[3]>.075 and a[8]<.25 and a[4]<.36
 end
 local sides,details,trees,pebbles,tufts,outcrops=0,0,0,0,0,0
 local stride=cols+2
 for j=1,rows do for i=1,cols do
  local k=j*stride+i+1
  local a=grid[k]
  local y=a[1]
  if y>grid[k-1][1] then sides=sides+1 end
  if y>grid[k+1][1] then sides=sides+1 end
  if y>grid[k-stride][1] then sides=sides+1 end
  if y>grid[k+stride][1] then sides=sides+1 end
  if kind=="temperate" and lip(a,grid[k-1],grid[k+1],grid[k-stride],grid[k+stride],x0+i*dt,z0+j*dt) then foam[k]=true end
  if foam[k] or (y>0 and a[6]>.960) then details=details+1 end
  heights[k]=y
  if is_tree(a,ix+i,iz+j,x0+i*dt,z0+j*dt) then
   trees=trees+1
   if broad_at(a,ix+i,iz+j,x0+i*dt,z0+j*dt) then broad=broad+1;canopy[k]=2
   else canopy[k]=1 end
  end
  local small=small_detail(a,ix+i,iz+j,x0+i*dt,z0+j*dt)
  if small==1 then pebbles=pebbles+1 elseif small==2 then tufts=tufts+1
  elseif small==3 then outcrops=outcrops+1 end
 end; if j%14==0 then tick() end end
 if kind=="temperate" then
  for j=1,rows+1 do
   for i=1,cols+1 do
    local k=j*stride+i+1
    local a,b,c,d=grid[k],grid[k-1],grid[k-stride],grid[k-stride-1]
    if eligible(a) and eligible(b) and eligible(c) and eligible(d) then
     local A,B,C,D=a[1],b[1],c[1],d[1]
     if math.max(A,B,C,D)-math.min(A,B,C,D)<=1.35 then
      corners[k]=ctx.continuous_ground and (a[10]+b[10]+c[10]+d[10])*.25 or (A+B+C+D)*.25
      if mesh_frustum and corners[k]>max_y then max_y=corners[k] end
     end
    end
   end
   if j%14==0 then tick() end
  end
 end
 -- Interior sides are now degenerate when both shared corner heights
 -- exist. Keep actual ledges and shoreline sides; do not emit empty triangles.
 local proof_sides=ctx.android_ground_probe and sides
 if ctx.continuous_ground then
  for j=1,rows do for i=1,cols do
   local k=j*stride+i+1;local y=grid[k][1]
   if y>grid[k-1][1] and corners[k+stride] and corners[k] then sides=sides-1 end
   if y>grid[k+1][1] and corners[k+1] and corners[k+stride+1] then sides=sides-1 end
   if y>grid[k-stride][1] and corners[k] and corners[k+1] then sides=sides-1 end
   if y>grid[k+stride][1] and corners[k+stride+1] and corners[k+stride] then sides=sides-1 end
  end;if j%14==0 then tick()end end
 end
 local function ground(k,y,u,v)
  local A,B,C,D=corners[k] or y,corners[k+1] or y,corners[k+stride+1] or y,corners[k+stride] or y
  if u>=v then return A+(B-A)*u+(C-B)*v end
  return A+(C-D)*u+(D-A)*v
 end
 -- Project the canopy onto neighbouring terrain vertices instead of
 -- painting isolated square shadows. The padded cells use the same tree
 -- test so independently generated chunks agree at the join.
 local canopy_shadow={}
 if kind=="temperate" then
  local function spill(k,i,j)
   canopy_shadow[k]=math.max(canopy_shadow[k] or 0,.19)
   if i<=cols then canopy_shadow[k+1]=math.max(canopy_shadow[k+1] or 0,.33) end
   if j<=rows then
    canopy_shadow[k+stride]=math.max(canopy_shadow[k+stride] or 0,.25)
    if i<=cols then canopy_shadow[k+stride+1]=math.max(canopy_shadow[k+stride+1] or 0,.44) end
   end
  end
  for k in pairs(canopy) do
   local j=floor((k-1)/stride)
   spill(k,k-1-j*stride,j)
  end
  for j=0,rows+1 do
   for i=0,cols+1 do
    if i==0 or i==cols+1 or j==0 or j==rows+1 then
     local k=j*stride+i+1
     if is_tree(grid[k],ix+i,iz+j,x0+i*dt,z0+j*dt) then spill(k,i,j) end
    end
   end
   if j%26==0 then tick() end
  end
 end
 local count=(cols*rows+sides+details)*6+trees*42+broad*12+pebbles*24+tufts*12+outcrops*54
 local data=buffer.create(count,{{name=hash("position"),type=buffer.VALUE_TYPE_FLOAT32,count=3},
  {name=hash("color"),type=buffer.VALUE_TYPE_FLOAT32,count=4}})
 local pos,col=buffer.get_stream(data,"position"),buffer.get_stream(data,"color")
 local index=0
 local function v(x,y,z,c)
  local p,q=index*3,index*4
  pos[p+1],pos[p+2],pos[p+3]=x,y,z
  col[q+1],col[q+2],col[q+3],col[q+4]=c[1],c[2],c[3],c[4] or 1
  index=index+1
 end
 local function top(x,y,z,w,d,c)
  v(x,y,z,c);v(x+w,y,z,c);v(x+w,y,z+d,c)
  v(x,y,z,c);v(x+w,y,z+d,c);v(x,y,z+d,c)
 end
 local function side(x,z,xx,zz,b,h,c)
  v(x,b,z,c);v(xx,b,zz,c);v(xx,h,zz,c)
  v(x,b,z,c);v(xx,h,zz,c);v(x,h,z,c)
 end
 -- Six lobes resolve the outline without making foliage a screen texture.
 -- Keep each crown rooted to the same sampled tile and vary by world cell.
 local ring_x={-1,-.60,.55,1,.48,-.58}
 local ring_z={.04,-.85,-.83,-.02,.86,.81}
 local ring_light={1.04,1.22,.99,.68,.78,.95}
 local function edge(x,z,xx,zz,b,h,y0,y1,c)
  v(x,y0 or b,z,c);v(xx,y1 or b,zz,c);v(xx,y1 or h,zz,c)
  v(x,y0 or b,z,c);v(xx,y1 or h,zz,c);v(x,y0 or h,z,c)
 end
 local function crown(x,y,z,w,d,tip,lower,leanx,leanz,tint,i,j,key)
  for edge=1,6 do
   local q=edge%6+1
   local r1=.81+.30*r(i,j,key+edge)
   local r2=.81+.30*r(i,j,key+q)
   local px,pz=x+ring_x[edge]*w*r1,z+ring_z[edge]*d*r1
   local qx,qz=x+ring_x[q]*w*r2,z+ring_z[q]*d*r2
   local py,qy=y+(r1-.96)*w*.55,y+(r2-.96)*w*.55
   local c=shade(tint,ring_light[edge])
   local edge_c=shade(c,.82)
   v(px,py,pz,edge_c);v(qx,qy,qz,edge_c);v(x+leanx,tip,z+leanz,shade(c,1.13))
   if lower then
    c=shade(c,.66)
    v(qx,qy,qz,c);v(px,py,pz,c);v(x,lower,z,c)
   end
  end
 end
 local function pine_dimensions(a,i,j)
  local scale=.73+r(i,j,29)*.56
  local slender=r(i,j,39)
  return scale,slender,(1.68+.72*slender+.60*a[6])*scale
 end
 local function pine(x,y,z,a,i,j)
  local scale,slender,ht=pine_dimensions(a,i,j)
  local width=(.78-.24*slender)*scale
  local leanx,leanz=(r(i,j,36)-.52)*.44*scale,(r(i,j,37)-.50)*.46*scale
  if not ctx.live_climate then
   local tint=color({.063,.294,.154},{.344,.626,.168},a[6]*.76)
   top(x-.27,y+.012,z-.29,.54,.58,shade(a[2],.82))
   crown(x,y+.04,z,width,width*.94,y+ht*.72,nil,leanx*.63,leanz*.63,tint,i,j,80)
   crown(x+leanx*.35,y+ht*.41,z+leanz*.35,width*.61,width*.55,y+ht,nil,leanx,leanz,
    shade(tint,1.10),i,j,90)
   return
  end
  local tint=color({.105,.245,.173},{.335,.453,.235},a[6]*.76)
  -- Same anchor, tip and twelve crown triangles. Three overlapping
  -- bough tiers with rotated, uneven edges, instead of two
  -- nested cones. Two former ground-patch triangles expose a woody stem;
  -- the existing canopy shadow stays.
  local bark={.245,.203,.129}
  local stem=.085*scale
  v(x-stem,y,z,bark);v(x+stem,y,z,bark);v(x+leanx*.32,y+ht*.43,z+leanz*.32,bark)
  v(x,y,z-stem,shade(bark,.85));v(x,y,z+stem,shade(bark,.85));v(x+leanx*.32,y+ht*.43,z+leanz*.32,bark)
  local phase=r(i,j,78)*math.pi*2
  local function tier(offset,radius,tip,dx,dz,key,green,turn)
   local points={}
   for edge=1,4 do
    local branch=r(i,j,key+edge)
    local angle=phase+turn+(edge-1)*math.pi*.5
    local wide=.86+branch*.27
    local px,pz=x+dx+math.cos(angle)*radius*wide,z+dz+math.sin(angle)*radius*wide*.93
    local py=y+ht*(offset+branch*.055)
    points[edge]={px,py,pz}
   end
   for edge=1,4 do
    local p,q=points[edge],points[edge%4+1]
    local sun=clamp(.90+((p[1]+q[1]-2*x)/radius)*-.10+((p[3]+q[3]-2*z)/radius)*-.13,.62,1.16)
    local face=shade(green,sun)
    v(p[1],p[2],p[3],shade(face,.91));v(q[1],q[2],q[3],shade(face,.86))
    v(x+dx+leanx*.4,tip,z+dz+leanz*.4,shade(face,1.20))
   end
  end
  tier(.09,width*1.12,y+ht*.51,leanx*.12,leanz*.12,80,tint,0)
  tier(.34,width*.81,y+ht*.78,leanx*.35,leanz*.35,90,shade(tint,1.07),.74)
  tier(.59,width*.48,y+ht,leanx*.60,leanz*.60,110,shade(tint,1.15),1.41)
 end
 local function broad_dimensions(a,i,j)
  local scale=.72+.58*r(i,j,29)
  local spread=r(i,j,39)
  return scale,spread,(.97+.60*a[6]+.28*(1-spread))*scale
 end
 local function broadleaf(x,y,z,a,i,j)
  local scale,spread,ht=broad_dimensions(a,i,j)
  local h,leaf=y+ht,y+ht*1.43
  local w,d=(.56+.36*spread)*scale,(.51+.30*r(i,j,35))*scale
  local ox,oz=(r(i,j,36)-.5)*.51*scale,(r(i,j,37)-.5)*.50*scale
  local tint=color(c_leafshade,c_leaflight,clamp(a[6]*.72+.12,0,1))
  local wood={.284,.218,.116}
  local function trunk(ax,az,bx,bz)
   v(ax,y,az,wood); v(bx,y,bz,wood); v(bx+ox,h,bz+oz,wood)
   v(ax,y,az,wood); v(bx+ox,h,bz+oz,wood); v(ax+ox,h,az+oz,wood)
  end
  top(x-.29,y+.01,z-.29,.58,.58,shade(a[2],.79))
  trunk(x-.08,z,x+.08,z)
  trunk(x,z-.08,x,z+.08)
  crown(x+ox,leaf,z+oz,w,d,leaf+(.62-.34*spread)*scale,h-.05,
   -ox*.70,.14*scale,tint,i,j,100)
 end
 local function outcrop(k,y,x,z,di,dj,c)
  local base,lip={},{}
  local rx=.22+.20*r(di,dj,63)
  local rz=.14+.15*r(di,dj,64)
  local tall=.21+.38*r(di,dj,65)
  if r(di,dj,86)<.17 then
   -- Keep a few larger ledges among the scree so groups read at phone scale.
   rx,rz,tall=rx*1.60,rz*1.36,tall*1.48
  end
  local skew=.22*(r(di,dj,66)-.5)
  local cx,cz=x+.49*dt,z+.50*dt
  local tint=color(c,{.46,.337,.245},.69)
  local face_light={.92,.76,.62,.77,1.02,1.13}
  local function at(nx,nz)
   return ground(k,y,clamp((nx-x)/dt,0,1),clamp((nz-z)/dt,0,1))
  end
  for n=1,6 do
   local bx=cx+rx*ring_x[n]*(.80+.35*r(di,dj,64+n))
   local bz=cz+rz*ring_z[n]+(bx-cx)*skew
   base[n]={bx,at(bx,bz)-.33,bz}
   local px,pz=mix(cx,bx,.57)+skew*.30,mix(cz,bz,.63)
   lip[n]={px,at(px,pz)+tall*(.41+.30*r(di,dj,71+n)),pz}
  end
  local peak={cx+skew*.47,at(cx+skew*.47,cz)+tall,cz-.08}
  for n=1,6 do
   local j=n%6+1
   local a,b,c1,d=base[n],base[j],lip[j],lip[n]
   local face=shade(tint,face_light[n])
   v(a[1],a[2],a[3],face);v(b[1],b[2],b[3],face);v(c1[1],c1[2],c1[3],face)
   v(a[1],a[2],a[3],face);v(c1[1],c1[2],c1[3],face);v(d[1],d[2],d[3],face)
   local light=shade(tint,face_light[n]*.34+.84)
   v(d[1],d[2],d[3],light);v(c1[1],c1[2],c1[3],light);v(peak[1],peak[2],peak[3],light)
  end
 end
 for j=1,rows do
  local z=(iz+j-rows*.5)*dt
  local zz=(iz+j+1-rows*.5)*dt
  for i=1,cols do
   local x=(ix+i-cols*.5)*dt
   local xx=(ix+i+1-cols*.5)*dt
   local k=j*stride+i+1
   local a=grid[k]
   local y,c=a[1],a[2]
   local l,ri,lo,hi=grid[k-1][1],grid[k+1][1],grid[k-stride][1],grid[k+stride][1]
   local slope=clamp((hi-lo)*.036+(ri-l)*.025,-.18,.23)
   local snow_slope
   if kind=="temperate" and y>0 and a[8]>.62 then
    local W,E,N,S=grid[k-1],grid[k+1],grid[k-stride],grid[k+stride]
    if W[9] and E[9] and N[9] and S[9] then
     snow_slope=clamp((S[9]-N[9])*.036+(E[9]-W[9])*.025,-.18,.23)
     local smooth=math.min(snow_step(a,W,abs(y-l)),snow_step(a,E,abs(y-ri)),
      snow_step(a,N,abs(y-lo)),snow_step(a,S,abs(y-hi)))
     if smooth>0 then slope=mix(slope,snow_slope,smooth) end
    end
   end
   local surface=shade(c,1+slope)
   if kind=="temperate" and y==0 then surface[4]=a[8] end
   local a0,a1,a2,a3=corners[k],corners[k+1],corners[k+stride+1],corners[k+stride]
   if a0 or a1 or a2 or a3 then
    local A,B,C,D=surface,surface,surface,surface
    if ctx.continuous_ground and y>2 and a[8]<.60 then
     local function dapple(b)
      local d=(canopy_shadow[b] or 0)*(1-a[8])
      return {surface[1]*(1-d*.94),surface[2]*(1-d*.83),surface[3]*(1-d*.37)}
     end
     A,B,C,D=dapple(k),dapple(k+1),dapple(k+stride+1),dapple(k+stride)
    end
    v(x,a0 or y,z,A);v(xx,a1 or y,z,B);v(xx,a2 or y,zz,C)
    v(x,a0 or y,z,A);v(xx,a2 or y,zz,C);v(x,a3 or y,zz,D)
   elseif kind=="temperate" and y>2 and a[8]<.60 and
       (canopy_shadow[k] or canopy_shadow[k+1] or canopy_shadow[k+stride] or canopy_shadow[k+stride+1]) then
    local function dapple(b)
     local d=(canopy_shadow[b] or 0)*(1-a[8])
     return {surface[1]*(1-d*.94),surface[2]*(1-d*.83),surface[3]*(1-d*.37)}
    end
    local A,B,C,D=dapple(k),dapple(k+1),dapple(k+stride+1),dapple(k+stride)
    v(x,y,z,A);v(xx,y,z,B);v(xx,y,zz,C)
    v(x,y,z,A);v(xx,y,zz,C);v(x,y,zz,D)
   else
    top(x,y,z,xx-x,zz-z,surface)
   end
   local soften=kind=="temperate" and a[3]>=.027 and a[8]<.70
   if y>l and not (ctx.continuous_ground and a3 and a0) then edge(x,zz,x,z,l,y,a3,a0,face(c,.82-.10*a[7],y-l,slope,soften,a,grid[k-1],snow_slope)) end
   if y>ri and not (ctx.continuous_ground and a1 and a2) then edge(xx,z,xx,zz,ri,y,a1,a2,face(c,.64-.10*a[7],y-ri,slope,soften,a,grid[k+1],snow_slope)) end
   if y>lo and not (ctx.continuous_ground and a0 and a1) then edge(x,z,xx,z,lo,y,a0,a1,face(c,.77-.10*a[7],y-lo,slope,soften,a,grid[k-stride],snow_slope)) end
   if y>hi and not (ctx.continuous_ground and a2 and a3) then edge(xx,zz,x,zz,hi,y,a2,a3,face(c,.73-.09*a[7],y-hi,slope,soften,a,grid[k+stride],snow_slope)) end
   if foam[k] then
    local stripe=color(c,c_foam,.21+.16*a[7]);stripe[4]=a[8]
    top(x+dt*.12,.024,z+dt*(.20+.47*a[6]),dt*(.42+.35*a[6]),dt*.09,stripe)
   elseif y>0 and a[6]>.960 then
    local tint=shade(c,(a0 or a1 or a2 or a3) and 1.08 or 1.25)
    local A,B,C,D=ground(k,y,.23,.67),ground(k,y,.86,.67),ground(k,y,.86,.86),ground(k,y,.23,.86)
    local u,w,p,q=x+dt*.23,x+dt*.86,z+dt*.67,z+dt*.86
    v(u,A+.035,p,tint);v(w,B+.035,p,tint);v(w,C+.035,q,tint)
    v(u,A+.035,p,tint);v(w,C+.035,q,tint);v(u,D+.035,q,tint)
   end
   local small=small_detail(a,ix+i,iz+j,x,z)
   if small~=0 then
    local di,dj=ix+i,iz+j
    local px,pz=x+.12+r(di,dj,41)*.29,z+.13+r(di,dj,44)*.29
    local y=ground(k,y,(px-x)/dt,(pz-z)/dt)
    if small==3 then
     outcrop(k,a[1],x,z,di,dj,c)
    elseif small==1 then
     local sz=.10+r(di,dj,49)*.13
     local h=.07+r(di,dj,52)*.14
     local ct=color(c,c_rock,.55)
     top(px,y+h,pz,sz,sz*.79,shade(ct,1.17))
     side(px,pz,px+sz,pz,y,y+h,shade(ct,.99))
     side(px+sz,pz,px+sz,pz+sz*.79,y,y+h,shade(ct,.70))
     side(px+sz,pz+sz*.79,px,pz+sz*.79,y,y+h,shade(ct,.82))
    else
     local sz=.08+r(di,dj,49)*.10
     local ht=.13+r(di,dj,52)*.20
     local ct=color(c,c_pine,.45)
     v(px-sz,y,pz,ct);v(px,y+ht,pz,shade(ct,1.21));v(px+sz,y,pz,ct)
     v(px+sz,y,pz,ct);v(px,y+ht,pz,shade(ct,1.21));v(px-sz,y,pz,ct)
     v(px,y,pz-sz,ct);v(px,y+ht,pz,shade(ct,1.21));v(px,y,pz+sz,ct)
     v(px,y,pz+sz,ct);v(px,y+ht,pz,shade(ct,1.21));v(px,y,pz-sz,ct)
    end
   end
   if canopy[k] then
    local di,dj=ix+i,iz+j
    local plant=canopy[k]==2 and broadleaf or pine
    plant(x+dt*.49,ground(k,y,.49,.52),z+dt*.52,a,di,dj)
   end
  end
  if j%9==0 then tick() end
 end
 assert(index==count,("%d != %d"):format(index,count))
 local ix_center=math.floor(cols*.5)
 local iz_center=math.floor(rows*.5)
 local center=grid[iz_center*stride+ix_center+1]
 local function bed(x,z,wants_crown)
  local i,j=floor((x-x0)/dt+1e-8),floor((z-z0)/dt+1e-8)
  if i<1 or i>cols or j<1 or j>rows then return nil end
  local k=j*stride+i+1
  local tip
  if wants_crown and canopy[k] then
   -- Same recorded roots and dimensions as the mesh. No new trees or arrays.
   local root=ground(k,heights[k],.49,.52)
   if canopy[k]==2 then
    local scale,spread,ht=broad_dimensions(grid[k],ix+i,iz+j)
    tip=root+ht*1.43+(.62-.34*spread)*scale
   else
    local _,_,ht=pine_dimensions(grid[k],ix+i,iz+j)
    tip=root+ht
   end
  end
  return ground(k,heights[k],(x-x0)/dt-i,(z-z0)/dt-j),canopy[k] and true or nil,heights[k],grid[k][2],grid[k][8],tip,grid[k][3]
 end
 -- The padded heights enclose all terrain and corner blends. Drawn detail
 -- extends less than three units past a tile edge and less than six
 -- vertically (the tallest canopy). Include extra space for downstream
 -- float32 rounding, and leave the actual ground vertices untouched.
 local bounds=mesh_frustum and {x0+dt-3,-.50,z0+dt-3,
  x0+(cols+1)*dt+3,max_y+6,z0+(rows+1)*dt+3} or nil
 local android_ground
 if ctx.android_ground_probe then
  local n=0
  for _ in pairs(corners) do n=n+1 end
  android_ground={corners=n,removed=proof_sides-sides,vertices=index,land=land}
 end
 return data,{bounds=bounds,cover=center[8],bed=bed,vertices=count,tile_count=cols*rows,land=land,trees=trees,pebbles=pebbles,tufts=tufts,outcrops=outcrops,h=center[3],lat=math.asin(d.y)*180/math.pi,lon=math.atan2(d.x,d.z)*180/math.pi,android_ground=android_ground}
end
return M
