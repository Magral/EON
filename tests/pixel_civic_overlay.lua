-- Real mature worlds through ordinary Turn API / legacy calendar, then actual
-- Scene.draw and Scene.pick. Only GUI allocation is mocked, not geography.
local function vec(x,y,z,w)return{x=x or 0,y=y or 0,z=z or 0,w=w or 0}end
vmath={vector3=vec,vector4=vec,quat_rotation_z=function(x)return x end}
sys={get_config_int=function(k,d)return k=="eon.pixel_globe" and 1 or d end}
hash=function(x)return x end
msg={post=function()end}
package.loaded.socket={gettime=os.clock}
local width=960
local function node(kind,p,size)return{kind=kind,p=p,size=size,enabled=true}end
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
local function ui()
 local function add(s,x,y,w,h,c,t)
  local n=node(t,vec(x,y),vec(w,h));n.color=c;s.nodes[#s.nodes+1]=n;return n
 end
 return {box=function(s,x,y,w,h,c)return add(s,x,y,w,h,c,"box")end,
  pie=function(s,x,y,w,h,c)return add(s,x,y,w,h,c,"pie")end,modes=function()end,theme=function()return "read-only-theme" end}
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
local function textname(w,id)
 for _,s in ipairs(w.civilization.societies)do if s.id==id then return Names.society(w,s):gsub("^Общество: ","") end end
end
local function checks(w,h)
 local p=h.pixel_paint;local towns=O.live(w)
 local expected={}
 for _,t in ipairs(towns)do
  local x,y,z=O.project(w.planet.map,w.planet.map.regions[t.region_id],p.cam.yaw,p.cam.pitch)
  if z>.055 then
   local r=expected[t.region_id] or {population=0,x=p.x+x*p.radius,y=p.y+y*p.radius,owners={}}
   r.population=r.population+t.population;r.owners[t.civilization_id]=true;expected[t.region_id]=r
  end
 end
 local count=0
 for _,m in ipairs(p.civic_markers)do
  local e=assert(expected[m.region_id]);count=count+1
  assert(math.abs(m.x-e.x)<1e-8 and math.abs(m.y-e.y)<1e-8 and m.population==e.population)
  local expected_hit
  for i=#p.settlement_targets,1,-1 do if hit(m,p.settlement_targets[i])then expected_hit=p.settlement_targets[i].id;break end end
  assert(expected_hit and Scene.pick(h,m)==expected_hit)
  expected[m.region_id]=nil
 end
 assert(next(expected)==nil and count>0)
 local shown,owners=0,{}
 for i,r in ipairs(p.civic_labels)do
  assert(Scene.pick(h,r)==r.id)
  assert(Scene.pick(h,{x=r.x-r.w*.5+1,y=r.y-r.h*.5+1})==r.id)
  if r.kind=="society" then
   assert(not owners[r.society_id]);owners[r.society_id]=true;shown=shown+1
   local full=assert(textname(w,r.society_id));assert(full==r.name or r.name:sub(-3)=="…" and full:sub(1,#r.name-3)==r.name:sub(1,-4))
   for _,m in ipairs(p.civic_markers)do
    assert(math.abs(r.x-m.x)>=(r.w+m.r*2)*.5+5 or math.abs(r.y-m.y)>=(r.h+m.r*2)*.5+5,"nonselected label covers a real pin")
   end
   for j,q in ipairs(p.civic_labels)do if i~=j then
    assert(math.abs(r.x-q.x)>=(r.w+q.w)*.5+6 or math.abs(r.y-q.y)>=(r.h+q.h)*.5+6,"overlapping label")
   end end
  end
 end
 assert(shown<=(width>=1100 and 3 or 2))
 return count,shown
end
local worlds={
 {ordinary(3874973,182,24,"6a8da41c"),5.2359877559829888,.34,1},
 {legacy(),math.pi/4,.34,59}
}
local total_labels=0
for _,case in ipairs(worlds)do
 local w,yaw,pitch,selected=case[1],case[2],case[3],case[4]
 local stamp=E.Save.boundary_stamp(w)
 for _,ww in ipairs({960,1200})do
  width=ww
  local h=state(w,yaw,pitch,selected)
  assert(Scene.draw(h,geom(width),ui()))
  local count,labels=checks(w,h)
  total_labels=total_labels+labels
  print("CIVIC ORBIT",w.meta.seed,w.meta.year,stamp,width,count,labels,#h.nodes)
  for _,l in ipairs(h.pixel_paint.civic_labels)do print("LABEL",l.kind,l.id,l.society_id,l.name,l.population,l.x,l.y,l.w,l.h)end
  local themed=state(w,yaw,pitch,selected,"temperature")
  assert(Scene.draw(themed,geom(width),ui()) and not themed.pixel_paint.civic_markers and not themed.pixel_paint.settlement_targets)
  assert(E.Save.boundary_stamp(w)==stamp)
 end
end
assert(total_labels>0,"natural worlds did not exercise the unselected label path")
print("PASS: mature recorded towns, exact projections, clickable labels, collision-free ordinary badges at two widths, theme unchanged, save invariant")
