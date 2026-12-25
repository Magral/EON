local E=require'scripts.eon';local W=require'scripts.world_slots';local V=require'scripts.chronicle_view';local F=require'scripts.figures_reader'
local A=require'scripts.chronicle_engineering_art';local Art=require'scripts.chronicle_art';local Portrait=require'hybrid.figure_portrait'
local _,view,before,after=require('tests.chronicle_literary_view_probe')(E,V,F,'art',true)
local function copy(t)if type(t)~="table"then return t end;local o={}for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function kept(w,id)for _,e in ipairs(w.chronicle.entries)do if e.id==id then return e end end end
local function para(t)local a={}for i,z in ipairs(t)do a[i]=z.text end return table.concat(a,"|")end
local colors={panel={.06,.09,.13,1},panel_alt={.08,.12,.17,1},accent={.30,.75,.70,1},muted={.52,.68,.72,1},text={.80,.87,.88,1},selected={.96,.71,.37,1},border={.14,.28,.31,1},background={.023,.055,.083,1}}
local function v(a,b,c,d)return {x=a or 0,y=b or 0,z=c or 0,w=d or 0}end
local function vec(a)return table.concat({a.x,a.y,a.z,a.w},",")end
local nodes,roots,marks
local function box(s,x,y,w,h,c)local n={pos=v(x,y),size=v(w,h),color=c};nodes[#nodes+1]=n;s.nodes[#s.nodes+1]=n;return n end
local function set(k)return function(n,a)n[k]=a end end
local mock=setmetatable({
 new_box_node=function(p,s)local n={pos=p,size=s};nodes[#nodes+1]=n;return n end,
 set_texture=set("texture"),play_flipbook=set("image"),set_position=set("pos"),set_size=set("size"),
 set_parent=function(n,p,keep)n.parent=p;n.keep=keep end,set_scale=set("scale"),set_material=set("material"),set_color=set("color"),
 set_clipping_mode=set("clip"),set_clipping_visible=set("visible"),get_size=function(n)return n.size end,
 set=function(n,k,a)n[k]=a end,get_screen_position=function(n)return n.pos end,
 delete_node=function(n)assert(not n.deleted);n.deleted=true end
},{__index=function()return function()end end})
local function text(s,x,y,t,f,c)local n={pos=v(x,y),text=t,scale=f,color=c};nodes[#nodes+1]=n;s.nodes[#s.nodes+1]=n end
local function color(n)return n.color and (n.color.x and vec(n.color) or table.concat(n.color,",")) or "1,1,1,1" end
local function abs(n)
 if not n.parent then return n.pos.x,n.pos.y,type(n.scale)=="table" and n.scale.x or 1 end
 local px,py,pf=abs(n.parent);local f=type(n.scale)=="table" and n.scale.x or 1
 if n.keep then return n.pos.x,n.pos.y,pf*f end
 return px+n.pos.x*pf,py+n.pos.y,pf*f
end
local function clipping(n)if n.clip then return n end;if n.parent then return clipping(n.parent) end end
local function record(w,e,ww,hh,which)
 nodes,roots,marks={},{},{}
 local fact=assert(A.pick(w,e));local u={box=box,text=text,colors=colors}
 u.equipment_portrait=function(l,p,x,y,d,look,fit,year)
  assert(l==fact.source.line and p==fact.source.person and year==fact.before.year and look.source==fact.before.id)
  local n,f=Portrait.draw(l,p,x,y,d,look,fit,year)
  assert(n and f and n.size.x<=fit.w+1 and n.size.y<=fit.h+1)
  roots[#roots+1]=n;return n,f
 end
 local s={world=w,nodes={}}
 if which=="new"then assert(A.draw(s,e,ww*.5,hh*.5,ww,hh,u)) else Art.record(s,e,e.source,ww*.5,hh*.5,ww,hh,u)end
 assert(#roots==(which=="new" and 2 or 0))
 for _,n in ipairs(nodes)do if n.image==fact.source.image then marks[#marks+1]=n end end
 assert(#marks==#roots)
 if #roots==2 then
  local zoom=roots[2];local clip=clipping(zoom);assert(clip and clip.visible==false and roots[1]~=zoom)
  local cx,cy=abs(zoom);assert(math.abs(cx+(fact.recipe.fx-.5)*zoom.size.x*fact.flip-clip.pos.x)<.001)
  assert(math.abs(cy-(fact.recipe.fy-.5)*zoom.size.y-clip.pos.y)<.001)
  assert(clipping(marks[2])==clip and zoom.size.x>roots[1].size.x*1.5)
  assert(zoom.figure_frame.x==cx and zoom.figure_frame.y==cy and math.abs(zoom.figure_frame.z-zoom.size.x)<.001 and math.abs(zoom.figure_frame.w-zoom.size.y)<.001)
 end
 for _,n in ipairs(nodes)do
  local x,y=abs(n)
  if n.material=="chronicle_plate" then print("PLATE",x,y,n.size.x,n.size.y,vec(n.plate_view),vec(n.plate_land))
  elseif n.material=="story_ocean_floor" then print("OCEAN",x,y,n.size.x,n.size.y,vec(n.floor_parameters),vec(n.floor_shape),vec(n.surface_optics))
  elseif n.text then
   local len=0 for _ in n.text:gmatch("[^\128-\191]")do len=len+1 end
   if which=="new"then assert(x-len*10.84375*n.scale*1.3*.5>=-1 and x+len*10.84375*n.scale*1.3*.5<=ww+1,n.text)end
   print("TEXT",x,y,n.text,n.scale,color(n))
  elseif n.image then
   local _,_,f=abs(n);local clip=clipping(n)
   if clip then print("CLIP_SPRITE",x,y,n.size.x,n.size.y,n.texture,n.image,color(n),f,"center",clip.pos.x,clip.pos.y,clip.size.x,clip.size.y)
   else print("SPRITE",x,y,n.size.x,n.size.y,n.texture,n.image,color(n),f,"center")end
  elseif not n.clip then print("BOX",x,y,n.size.x,n.size.y,color(n))end
 end
end
-- Execute the ordinary list function from the actual GUI script, preserving
-- the same card/page actions while toggling only the new art hook.
local function list(w,e,width)
 local src=assert(io.open("main/eon.gui_script")):read("*a")
 local body=assert(src:match("(local function draw_history%(self, g%).-)local ARCHIVE_PORTRAIT_SIZE"))
 local blank=function()return {}end
 local env=setmetatable({hash=function(a)return a end,EON=E,FiguresReader=F,ChronicleView=V,HISTORY_PAGE_SIZE=4,
  TurnUI=require "scripts.civilization_turn_ui",Navigation=require "scripts.ui_navigation",integer=tostring,
  vmath={vector4=v},gui={set_pivot=blank},COLORS=colors,add_box=box,add_text=text,history_wrap=blank,
  current_chronicle_focus=function()end,read_society_milestone=blank,draw_society_milestone=blank,draw_disaster_impact=blank,
  history_site=function()end,history_landscape=function()end,ChronicleArt={record=blank},Story={names=require "scripts.species_names"},
  add_button=function(s,x,y,w,h,t,a)s.buttons[#s.buttons+1]={node={},action=a,x=x,y=y,w=w,h=h}end,
  draw_history_event=function(s,g,q)s.drawn=q.id end}, {__index=_G})
 local enabled,seen=true,0
 env.require=function(k)
  if k=="scripts.chronicle_engineering_art" then return {draw=function(s,q,x,y,ww,hh,u)
   if not enabled then return false end
   local ok=A.draw(s,q,x,y,ww,hh,u);if ok and q.id==e.id then seen=seen+1 end;return ok
  end}end
  if k=="scripts.chronicle_situation_view" then return setmetatable({draw=blank},{__index=require(k)})end
  if k=="pixel.scene" then return {enabled=function()return false end}end
  if k=="scripts.chronicle_succession_art" or k=="scripts.chronicle_equipment_art" then return {draw=function()return false end}end
  return require(k)
 end
 local draw=setfenv(assert(loadstring(body.."\nreturn draw_history")),env)()
 local _,total=E.Chronicle.page(w,0,"civilization",4)
 local offset
 for i=0,total-1,4 do for _,q in ipairs(E.Chronicle.page(w,i,"civilization",4))do if q.id==e.id then offset=i end end end
 assert(offset)
 local function run(on)
  enabled=on;nodes={};local s={world=w,world_index=1,view="history",paused=true,turn_clock=true,history_filter="civilization",history_offset=offset,nodes={},buttons={}}
  draw(s,{width=width,height=540,margin=math.max(14,.018*width)})
  local out={}for _,b in ipairs(s.buttons)do out[#out+1]=table.concat({b.action,b.x or "",b.y or "",b.w or "",b.h or ""},":")end
  return table.concat(out,"|")
 end
 local vg,gg=vmath,gui;vmath,gui={vector4=v,vector3=v},mock
 assert(run(false)==run(true) and seen==1)
 vmath,gui=vg,gg
end
for _,t in ipairs{{1047290,158,128,86,99,1985328712,"citizen_grazer_upright_tools"},
                  {3874973,182,230,178,147,1416560823,"citizen_filter_risen_metal"}}do
 local w=assert(W.new_standard(t[1],true,true));local r=E.RNG.for_biosphere(w);while w.meta.year<t[2]do E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w)end
 end
 local e=assert(kept(w,t[3]));local p=assert(A.pick(w,e));assert(p.before.id==t[4] and p.before.year==t[5] and p.source.person.portrait.k==t[6] and p.source.image==t[7])
 local stamp=assert(E.Save.boundary_stamp(w))
 local broken=copy(w);for i=#broken.chronicle.entries,1,-1 do if broken.chronicle.entries[i].id==t[4] then table.remove(broken.chronicle.entries,i)end end
 assert(not A.pick(broken,kept(broken,e.id)))
 broken=copy(w);for i=#broken.civilization.events,1,-1 do local q=broken.civilization.events[i];if q.kind=="technology" and q.year==p.before.year and q.civilization_id==e.society_id then table.remove(broken.civilization.events,i)end end
 assert(not A.pick(broken,kept(broken,e.id)))
 local vg,gg=vmath,gui;vmath={vector4=v,vector3=v};gui=mock;nodes={}
 local state={world=w,nodes={{sentinel=true}}}
 local u={box=box,text=text,colors=colors}
 for _,z in ipairs{{179,152},{208,124},{349,287},{397,274}}do assert(not A.draw(state,e,0,0,z[1],z[2],u));assert(#state.nodes==1 and #nodes==0)end
 for _,size in ipairs{{209,152},{397,287}}do for _,fail in ipairs{1,2}do
  nodes={};local call=0
  u.equipment_portrait=function(...)
   call=call+1;if call==fail then return nil end
   return Portrait.draw(...)
  end
  assert(not A.draw(state,e,0,0,size[1],size[2],u) and #state.nodes==1 and state.nodes[1].sentinel)
  for _,n in ipairs(nodes)do if not n.parent then assert(n.deleted)end end
 end end
 vmath,gui=vg,gg
 for _,width in ipairs{960,1200}do
  list(w,e,width)
  local a,b,m=view(w,e,width,before);local j,c,n=view(w,e,width,after)
  assert(para(a)==para(j) and b==c and m~=n and n:find("МЕСТО И АВТОР ОТКРЫТИЯ НЕ ЗАПИСАНЫ",1,true))
  for i,q in ipairs(j)do assert(q.x==a[i].x and q.y==a[i].y and q.w==a[i].w and q.scale==a[i].scale)end
  vmath,gui={vector4=v,vector3=v},mock
  for _,compact in ipairs{false,true}do
   local ww=compact and (width-2*math.max(14,.018*width)-42)/4-12 or math.min(width-2*math.max(14,.018*width),1060)*.43
   local hh=compact and 323*.47 or 287
   for _,which in ipairs{"old","new"}do
    print("SCENE",table.concat({t[1],e.id,width,tostring(compact),which},"/"),math.floor(ww+.5),math.floor(hh+.5),stamp)
    record(w,e,ww,hh,which);print("END")
   end
  end
  vmath,gui=vg,gg
 end
 assert(stamp==E.Save.boundary_stamp(w));print("PASS",t[1],e.id,stamp);io.flush()
end
