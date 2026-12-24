-- Real mature worlds through ordinary Turn API / legacy calendar, then actual
-- Scene.draw and Scene.pick. Only GUI allocation is mocked, not geography.
local function vec(x,y,z,w)return{x=x or 0,y=y or 0,z=z or 0,w=w or 0}end
vmath={vector3=vec,vector4=vec,quat_rotation_z=function(x)return x end}
sys={get_config_int=function(k,d)return k=="eon.pixel_globe" and 1 or d end}
hash=function(x)return x end
msg={post=function()end}
package.loaded.socket={gettime=os.clock}
local width=960
local created={}
local function node(kind,p,size)local n={kind=kind,p=p,size=size,enabled=true};created[#created+1]=n;return n end
gui=setmetatable({
 new_box_node=function(p,size)return node("box",p,size)end,
 new_text_node=function(p,v)local n=node("text",p);n.text=v;return n end,
 new_pie_node=function(p,size)return node("pie",p,size)end,
 set_color=function(n,c)if n then n.color=c end end,
 set_enabled=function(n,v)if n then n.enabled=v end end,
 set_rotation=function(n,v)if n then n.rotation=v end end,
 set_scale=function(n,v)if n then n.scale=v end end,
 set_inner_radius=function(n,v)if n then n.inner=v end end,
 set_texture=function(n,v)n.texture=v end,play_flipbook=function(n,v)n.flip=v end,
 set_material=function(n,v)n.material=v end,set_font=function(n,v)n.font=v end,
 set_size=function(n,v)n.size=v end,
 get_width=function()return width end,get_height=function()return 540 end,
 set_parent=function(n,p)n.parent=p end,set_pivot=function(n,p)n.pivot=p end,
 PIVOT_CENTER="center",PIVOT_S="south",PIVOT_W="west",
}, {__index=function()return function()end end})
local E=require "scripts.eon"
local W=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local Names=require "scripts.species_names"
local O=require "pixel.observations"
local Camera=require "pixel.approach"
local Scene=require "pixel.scene"
local Layout=require "visual_core.screen_layout"
local Surface=require "pixel.surface_climate"
local function ordinary(seed,target,turns,stamp)
 local w=assert(W.new_standard(seed,true,true))
 local count=0
 repeat
  local r=assert(T.start(w));count=count+1
  while r.phase=="seeking" do w,r=T.advance_detached(w,function()return true end);assert(w,r)end
  if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
  elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",function()return true end))
  else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet")end
 until w.meta.year>=target
 assert(w.meta.year==target and count==turns and E.Save.boundary_stamp(w)==stamp)
 return w
end
local function legacy()
 local w=assert(W.new_standard(87867631,false))
 local rng=E.RNG.for_biosphere(w)
 local guard=0
 while w.meta.year<224 or w.planet.climate.season_index~=4 do
  if w.meta.year>224 then error("missed paused legacy season")end
  local was_pending=w.creator.pending
  E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
  if not was_pending and w.creator.pending then
   local chosen
   for _,o in ipairs(E.Creator.options(w,w.creator.pending))do
    if o.cost==0 or w.creator.influence>=o.cost then chosen=o;break end
   end
   assert(chosen and E.Creator.choose(w,w.creator.pending.id,chosen.id))
   E.Chronicle.collect(w)
  end
  guard=guard+1;assert(guard<1000)
 end
 return w
end
local function geom(w)
 local margin=math.max(14,w*.018)
 local map_area=w*.67
 local _,_,_,_,gw,gh=Layout.fit(1.76,1,map_area,math.min(540*.68,map_area*.59),"contain")
 return {width=w,height=540,margin=margin,grid_width=gw,grid_height=gh,
  planet_diameter=math.min(map_area-24,(491-68-32)*8/7),
  map_left=margin+(map_area-gw)*.5,map_bottom=279.5-gh*.5,map_near_top=491,map_near_bottom=65,
  map_end=margin+map_area,layer_y=51}
end
local Fauna=require "hybrid.story_fauna"
local function ui(active)
 local function add(s,x,y,w,h,c,t)
  local n=node(t,vec(x,y),vec(w,h));n.color=c;s.nodes[#s.nodes+1]=n;return n
 end
 return {box=function(s,x,y,w,h,c)return add(s,x,y,w,h,c,"box")end,
  pie=function(s,x,y,w,h,c)return add(s,x,y,w,h,c,"pie")end,
  portrait=active and function(s,sp,x,y,d,_,_,opts)
   local f,r,t,_,plan=Fauna.shape(sp,s.world.meta.seed);assert(f)
   local root=Fauna.draw(sp,s.world.meta.seed,x,y,d*.92,opts)
   assert(root);root.species=sp.id;s.nodes[#s.nodes+1]=root
   return root,true
  end or nil,
  modes=function(s,g,legend)s.legend=legend end,theme=function()return "read-only-theme" end}
end
local function state(w,yaw,pitch,sel,layer)
 local job={seed=w.meta.seed,world=w,snapshot=Surface.snapshot(w,false),done=true,facts={yaw=yaw,pitch=pitch}}
 job.cam=Camera.new(job)
 return {world=w,view="map",selected_region=sel,layer=layer or "biome",nodes={},pixel_job=job}
end
local function hit(p,t)
 return t.h and math.abs(p.x-t.x)<=t.w*.5 and math.abs(p.y-t.y)<=t.h*.5
  or t.r and (p.x-t.x)^2+(p.y-t.y)^2<=t.r*t.r
end

local worlds={
 {ordinary(3874973,182,24,"6a8da41c"),5.2359877559829888,.34,1},
 {legacy(),math.pi/4,.34,59}
}
local total=0
local function snap(s)
 local p=s.pixel_paint
 local t={}
 for _,k in ipairs(p.settlement_targets or {})do t[#t+1]=table.concat({k.id,k.x,k.y,k.w or 0,k.h or 0,k.r or 0},":")end
 return table.concat(t,"|")
end
local function check(w,s,b)
 local p=s.pixel_paint
 local known={}
 local towns=O.live(w);for _,t in ipairs(towns)do known[t.region_id]=true end
 local marks=assert(p.wildlife_marks)
 local seen={}
 -- Stable actual remaining fauna: no artificial replacement for the
 -- removed plant icons, no change to the original animal positions.
 local expected=w.meta.seed==3874973 and {[22]="filter_feeder",[24]="grazer"}
    or {[27]="filter_feeder",[width==960 and 89 or 9]="grazer"}
 assert(#marks==2)
 assert(snap(s)==snap(b),"existing civic targets changed")
 assert(s.legend:find("ДИКИЕ ЖИВОТНЫЕ",1,true))
 for _,m in ipairs(marks)do
  local x,y,z=O.project(w.planet.map,w.planet.map.regions[m.region],p.cam.yaw,p.cam.pitch)
  assert(z>.20 and math.abs(m.x-(p.x+x*p.radius))<1e-8 and math.abs(m.y-(p.y+y*p.radius))<1e-8)
  assert(m.role~="producer" and m.species.role~="producer" and not known[m.region] and not seen[m.region] and not seen[m.species.id] and m.amount==(m.species.populations or {})[m.region] and m.amount>.5)
  seen[m.region]=true;seen[m.species.id]=true
  assert(expected[m.region]==m.species.id);expected[m.region]=nil
  assert(Scene.pick(s,m)==m.region and Scene.pick(s,{x=m.x+m.r-1,y=m.y})==m.region,"medallion did not select actual region")
  for _,q in ipairs(p.settlement_targets)do
   local dx,dy=math.abs(m.x-q.x),math.abs(m.y-q.y)
   if q.h then assert(math.max(0,dx-q.w*.5)^2+math.max(0,dy-q.h*.5)^2>=(m.r+5)^2)
   else assert(dx*dx+dy*dy>=(m.r+q.r+7)^2)end
   assert(Scene.pick(s,q)==Scene.pick(b,q),"previous civic pick changed")
  end
  print("MARK",w.meta.seed,w.meta.year,width,m.region,m.species.id,m.role,m.amount,m.x,m.y,m.r)
 end
 assert(next(expected)==nil)
 total=total+#marks
 return #marks
end
local function dump(w,s,nodes)
 local path=arg[1]
 if not path then return end
 local f=assert(io.open(path.."/"..w.meta.seed.."-"..width.."-wildlife-nodes.tsv","w"))
 for i,n in ipairs(nodes)do n.index=i end
 local function val(n,k,default)return n and n[k] or default end
 for i,n in ipairs(nodes)do
  local p,sz,c,r=n.p,n.size,n.color,n.rotation
  if n.enabled and (n.kind=="pie" or n.flip) then
   f:write(table.concat({i,n.parent and n.parent.index or 0,n.kind,n.flip or "-",n.pivot or "center",
    p.x,p.y,val(sz,"x",0),val(sz,"y",0),val(c,"x",1),val(c,"y",1),val(c,"z",1),val(c,"w",1),
    n.inner or 0,val(r,"z",0),val(n.scale,"x",1),val(n.scale,"y",1)},"\t"),"\n")
  end
 end
 f:close()
end
for _,case in ipairs(worlds)do
 local w,yaw,pitch,sel=unpack(case)
 local stamp=E.Save.boundary_stamp(w)
 for _,ww in ipairs({960,1200})do
  width=ww
  local b=state(w,yaw,pitch,sel);created={};assert(Scene.draw(b,geom(width),ui(false)))
  local count=#created
  local h=state(w,yaw,pitch,sel);created={}
  local began=os.clock();assert(Scene.draw(h,geom(width),ui(true)))
  local source_ms=(os.clock()-began)*1000
  local marks=check(w,h,b)
  local extra={};for i=count+1,#created do extra[#extra+1]=created[i]end
  -- Same preexisting GUI node order. Only the new medallion children follow.
  dump(w,h,extra)
  print("SCENE",w.meta.seed,w.meta.year,stamp,width,marks,#h.nodes-#b.nodes,#created-count,("source_ms=%.3f"):format(source_ms))
  for _,layer in ipairs({"temperature","migration","species"})do
   local m=state(w,yaw,pitch,sel,layer);created={}
   assert(Scene.draw(m,geom(width),ui(true)) and not m.pixel_paint.wildlife_targets)
  end
  local hist=state(w,yaw,pitch,sel);hist.history_visit=true
  assert(Scene.draw(hist,geom(width),ui(true)) and not hist.pixel_paint.wildlife_targets)
  local pending=state(w,yaw,pitch,sel);pending.pixel_job.done=false
  assert(Scene.draw(pending,geom(width),ui(true)) and not pending.pixel_paint.wildlife_targets)
  assert(E.Save.boundary_stamp(w)==stamp)
 end
end
assert(total==8)
print("PASS: actual wild taxa, true region centers, original city hits, thematic and archive separation, both widths, same save. GUI mocked, not native.")
