local ffi=require "ffi"
local capture=arg[1]=="capture"
local outdir=arg[2] or "."
vmath={vector3=function(x,y,z)return {x=x,y=y,z=z} end}
sys={get_config_int=function(_,d)return d end}
hash=function(x)return x end
package.loaded.socket={gettime=os.clock}
buffer={VALUE_TYPE_FLOAT32=1,VALUE_TYPE_UINT8=2,create=function(n,spec)
 local d={n=n}
 for _,a in ipairs(spec)do d[a.name]=ffi.new((a.type==1 and "float" or "uint8_t").."[?]",n*a.count+1)end
 return d
end,get_stream=function(d,k)return d[k]end,
copy_buffer=function(dst,i,src,j,n)
 for k,s in pairs({position=3,color=4})do ffi.copy(dst[k]+i*s+1,src[k]+j*s+1,n*s*4)end
end}
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local Surface=require "pixel.surface_climate"
local Tiles=require "pixel.tiles"
local Patch=require "pixel.patch"
local Obs=require "pixel.observations"
local function ordinary()
 local w=assert(W.new_standard(3874973,true,true));local count=0
 repeat
  local r=assert(T.start(w));count=count+1
  while r.phase=="seeking" do w,r=T.advance_detached(w,function()return true end);assert(w,r)end
  if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
  elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",function()return true end))
  else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet")end
 until w.meta.year>=182
 assert(w.meta.year==182 and count==24 and E.Save.boundary_stamp(w)=="6a8da41c")
 return w
end
local function legacy()
 local w=assert(W.new_standard(87867631,false));local rng=E.RNG.for_biosphere(w);local guard=0
 while w.meta.year<224 or w.planet.climate.season_index~=4 do
  assert(w.meta.year<=224)
  local was_pending=w.creator.pending
  E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
  if not was_pending and w.creator.pending then
   for _,o in ipairs(E.Creator.options(w,w.creator.pending))do
    if o.cost==0 or w.creator.influence>=o.cost then assert(E.Creator.choose(w,w.creator.pending.id,o.id));E.Chronicle.collect(w);break end
   end
  end
  guard=guard+1;assert(guard<1000)
 end
 assert(E.Save.boundary_stamp(w)=="3f19ac3b")
 return w
end
local function save(path,b,key,dim,bytes)
 if not capture then return end
 local f=assert(io.open(outdir.."/"..path,"wb"))
 f:write(ffi.string(b[key]+1,b.n*dim*bytes));f:close()
end
local function dumpmesh(prefix,data)
 save(prefix.."-position.bin",data,"position",3,4);save(prefix.."-color.bin",data,"color",4,4)
end
local Towns=require"pixel.towns"
local Stream=require"pixel.stream"
local Camera=require"pixel.approach"
local last_buffer
resource={set_buffer=function(_,buffer)last_buffer=buffer end}
local smooth=false
sys.get_config_int=function(k,d)return k=="eon.experimental_continuous_ground" and smooth and 1 or d end
local worlds={{ordinary(),101,2.45},{legacy(),59,1.52}}
local dt,N=Patch.STEP,Patch.N
local function round(x)return math.floor(x+.5)end
local function mesh_index(mesh,cx,cz,queries)
 local x0,z0=(cx*N-N*.5)*dt,(cz*N-N*.5)*dt
 local wanted={}
 for _,q in ipairs(queries)do
  local i,j=math.floor((q.x-x0)/dt+1e-8),math.floor((q.z-z0)/dt+1e-8)
  wanted[i..":"..j]=true
 end
 local cells={}
 local pos=mesh.position
 for k=0,mesh.n-3,3 do
  local p=k*3+1
  local x1,y1,z1=pos[p],pos[p+1],pos[p+2]
  local x2,y2,z2=pos[p+3],pos[p+4],pos[p+5]
  local x3,y3,z3=pos[p+6],pos[p+7],pos[p+8]
  local l,r=math.min(x1,x2,x3),math.max(x1,x2,x3)
  local n,s=math.min(z1,z2,z3),math.max(z1,z2,z3)
  if math.abs(r-l-dt)<1e-4 and math.abs(s-n-dt)<1e-4 then
   local i,j=round((l-x0)/dt),round((n-z0)/dt)
   local id=i..":"..j
   if wanted[id] and math.abs(l-x0-i*dt)<1e-4 and math.abs(n-z0-j*dt)<1e-4 then
    local q=cells[id] or {};cells[id]=q
    q[#q+1]={x1,y1,z1,x2,y2,z2,x3,y3,z3}
   end
  end
 end
 local maxerr=0
 for _,q in ipairs(queries)do
  local i,j=math.floor((q.x-x0)/dt+1e-8),math.floor((q.z-z0)/dt+1e-8)
  local triangles=assert(cells[i..":"..j],"missing ground cell")
  local found
  local best=math.huge
  for _,t in ipairs(triangles)do
   local a,b,c,d=t[4]-t[1],t[6]-t[3],t[7]-t[1],t[9]-t[3]
   local det=a*d-b*c
   if math.abs(det)>1e-8 then
    local px,pz=q.x-t[1],q.z-t[3]
    local u,v=(px*d-pz*c)/det,(a*pz-b*px)/det
    if u>=-1e-4 and v>=-1e-4 and u+v<=1.0001 then
     local y=t[2]+u*(t[5]-t[2])+v*(t[8]-t[2])
     best=math.min(best,math.abs(y-q.y));found=true
    end
   end
  end
  assert(found and best<2e-5,("bed/mesh %f %f %f"):format(q.x,q.z,best))
  maxerr=math.max(maxerr,best)
 end
 return maxerr,#queries
end
for _,case in ipairs(worlds)do
 local w,id,zoom=unpack(case)
 local X,Y,Z=Obs.xyz(w.planet.map,w.planet.map.regions[id])
 local d=vmath.vector3(X,Y,Z)
 local stamp=E.Save.boundary_stamp(w)
 local town,society=E.Civilization.region(w,id)
 local stock
 for _,mode in ipairs({"base","smooth"})do
  smooth=mode=="smooth"
  local prefix=w.meta.seed.."-"..mode
  local ctx=Patch.context(w.meta.seed,d,Surface.snapshot(w,true))
  assert((ctx.continuous_ground or false)==smooth)
  local facts,meshes,queries,grid,stats={},{},{},{},{}
  for _,coord in ipairs({{0,0},{1,0},{0,-1}})do
   local cx,cz=unpack(coord);local index=cx..":"..cz
   local data,f=Patch.chunk(ctx,cx,cz)
   facts[index]=f;meshes[index]=data;queries[index]={}
   local bed=f.bed
   grid[index]={facts={bed=function(x,z,crown)
    local y,tree,stock,col,ice,tip,h=bed(x,z,crown)
    if y~=nil then queries[index][#queries[index]+1]={x=x,z=z,y=y} end
    return y,tree,stock,col,ice,tip,h
   end}}
   dumpmesh(prefix.."-ground-"..cx.."-"..cz,data)
   print("GROUND",prefix,index,f.vertices,f.land,f.trees,f.pebbles,f.tufts,f.outcrops)
   stats[index]={vertices=f.vertices,land=f.land,trees=f.trees,pebbles=f.pebbles,tufts=f.tufts,outcrops=f.outcrops,h=f.h,cover=f.cover,tile_count=f.tile_count}
   if stock then for k,v in pairs(stats[index])do if k~="vertices" then assert(v==stock.stats[index][k])end end;assert(f.vertices<stock.stats[index].vertices)end
  end
  local masks={};local maxdiff=0
  for _,coord in ipairs({{0,0},{1,0},{0,-1}})do
   local cx,cz=unpack(coord);local k=cx..":"..cz
   local f=facts[k]
   for i=1,N,5 do for j=1,N,5 do
    local x=(cx*N+i-N*.5+.32)*dt;local z=(cz*N+j-N*.5+.28)*dt
    local y,tree,orig,_,ice,_,h=f.bed(x,z)
    assert(y~=nil)
    local a={y=y,tree=tree,h=h,ice=ice,orig=orig}
    masks[#masks+1]=a
    queries[k][#queries[k]+1]={x=x,z=z,y=y}
    if stock then
     local b=stock.masks[#masks]
     assert(a.tree==b.tree and a.h==b.h and a.ice==b.ice and a.orig==b.orig and (a.y==0)==(b.y==0))
     if h<=.075 or ice>=.60 then assert(math.abs(a.y-b.y)<1e-8,"shore or ice changed") end
     maxdiff=math.max(maxdiff,math.abs(a.y-b.y))
    end
   end end
  end
  local live={x=0,z=0,mode="down",stream={ready=true,revision=1,ctx=ctx,grid=grid}}
  local stockprint=print;local modules
  print=function(...)
   local line=tostring(select(1,...))
   if line:find("EON PIXEL TOWN",1,true) and line:find("sector="..id.." ",1,true) then
    modules=tonumber(line:match("modules=(%d+)"))
   end
   stockprint(...)
  end
  Towns.step(live,w);local foundation=last_buffer;print=stockprint;assert(modules)
  assert(live.stream.town_resident_vertices==0)
  live.mode="ground";Towns.step(live,w);local houses=last_buffer
  local residents=live.stream.town_resident_vertices
  print("TOWN",prefix,town.id,town.population,foundation.n,houses.n,residents)
  dumpmesh(prefix.."-town",houses)
  assert(houses.n-foundation.n==residents)
  if stock then assert(residents==stock.residents and modules==stock.modules,"stock resident marks or building modules lost")
  else stock={residents=residents,modules=modules,masks=masks,stats=stats}end
  for _,x in ipairs({0,12,35,47.5,49,77.7})do
   local k=Patch.chunk_at(x)..":0"
   local y=assert(grid[k].facts.bed(x,0))
   assert(Stream.height(live.stream,x,0))
   print("SUPPORT",prefix,x,y,Stream.height(live.stream,x,0))
  end
  local maxerr,all=0,0
  for k,q in pairs(queries)do
   local cx,cz=k:match("(-?%d+):(-?%d+)")
   local e,n=mesh_index(meshes[k],tonumber(cx),tonumber(cz),q)
   maxerr=math.max(maxerr,e);all=all+n
  end
  assert(maxdiff<.55)
  print("MESH_SUPPORT",prefix,all,maxerr,"MAX_ALT_DELTA",maxdiff)
  local seam=Patch.SIZE*.5+dt
  local crossings,lowest=0,0
  for j=1,N do
   local z=(j-N*.5+.3)*dt
   local yl,_,_,_,_,_,hl=facts["0:0"].bed(seam-1e-6,z)
   local yr,_,_,_,_,_,hr=facts["1:0"].bed(seam+1e-6,z)
   if yl and yr and yl>0 and yr>0 and hl>.075 and hr>.075 then
    crossings=crossings+1;lowest=math.max(lowest,math.abs(yl-yr))
   end
  end
  if smooth and w.meta.seed==87867631 then assert(crossings==145 and lowest<3e-6)end
  print("SEAM",prefix,crossings,lowest)
  -- Actual Camera toggle/return bookmark; the pan's endpoint already has
  -- actual mesh and filtered support, not an invented height or site.
  local camera=Camera.new({facts={yaw=0,pitch=0}})
  assert(Camera.toggle(camera,w,w.planet.map.regions[id],Surface.snapshot(w,true)))
  camera.stream.ready=true;camera.stream.grid=grid;camera.stream.queue={}
  for n=1,160 do Camera.step(camera,.06,true);if camera.mode=="ground" then break end end
  assert(camera.mode=="ground" and camera.lzoom==zoom)
  camera.x,camera.z,camera.wantx,camera.wantz=77.7,0,77.7,0
  camera.surface_y=assert(Stream.height(camera.stream,77.7,0))
  local y=camera.surface_y
  assert(Camera.toggle(camera,w,w.planet.map.regions[id]))
  for n=1,80 do Camera.step(camera,.06,true);if camera.mode=="orbit" then break end end
  local yaw,pitch=camera.yaw,camera.pitch
  assert(Camera.toggle(camera,w,w.planet.map.regions[id],Surface.snapshot(w,true)))
  assert(math.abs(camera.x-77.7)<1e-10 and math.abs(camera.z)<1e-10 and math.abs(camera.target_yaw-yaw)<1e-10 and math.abs(camera.target_pitch-pitch)<1e-10)
  camera.stream.ready=true;camera.stream.grid=grid;camera.stream.queue={}
  for n=1,160 do Camera.step(camera,.06,true);if camera.mode=="ground" then break end end
  assert(camera.mode=="ground" and math.abs(camera.surface_y-y)<1e-8)
  if capture and w.meta.seed==3874973 then
   -- Separate visible shore control, not a second settlement or new site.
   local coast_x,coast_z=-27,10
   local coast_y=assert(facts["0:0"].bed(coast_x,coast_z))
   local data=Patch.chunk(ctx,-1,0)
   dumpmesh(prefix.."-ground--1-0",data)
   local pt=Patch.direction(ctx,coast_x,coast_z);local _,wet,temp=ctx.sample(pt.x,pt.y,pt.z)
   local f=assert(io.open(outdir.."/"..prefix.."-coast-camera.txt","w"));f:write(("%s %s %s %s %s %s\n"):format(coast_y,zoom,coast_x,coast_z,wet,temp));f:close()
  end
  local ground=assert(Stream.height(live.stream,0,0))
  if capture then local _,wet,temp=ctx.sample(d.x,d.y,d.z);local f=assert(io.open(outdir.."/"..prefix.."-camera.txt","w"));f:write(("%s %s %s %s\n"):format(ground,zoom,wet,temp));f:close()end
  assert(E.Save.boundary_stamp(w)==stamp)
 end
end
