local E=require'scripts.eon';local W=require'scripts.world_slots';local V=require'scripts.chronicle_view';local F=require'scripts.figures_reader'
local A=require'scripts.chronicle_landscape_art';local Art=require'scripts.chronicle_art';local Portrait=require'hybrid.figure_portrait'
local _,view,_,after=require('tests.chronicle_literary_view_probe')(E,V,F,'art',true)
local metric=resource.get_text_metrics
resource.get_text_metrics=function(font,text,opt)
 if opt then return metric(font,text,opt)end
 local n=0 for _ in text:gmatch("[^\128-\191]")do n=n+1 end
 return {width=n*10.84375,height=22}
end
local function copy(t)if type(t)~="table"then return t end;local o={}for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function kept(w,id)for _,e in ipairs(w.chronicle.entries)do if e.id==id then return e end end end
local function para(t)local a={}for i,z in ipairs(t)do a[i]=z.text end return table.concat(a,"|")end
local colors={panel={.06,.09,.13,1},panel_alt={.08,.12,.17,1},accent={.30,.75,.70,1},muted={.52,.68,.72,1},text={.80,.87,.88,1},selected={.96,.71,.37,1},border={.14,.28,.31,1},background={.023,.055,.083,1}}
local function v(a,b,c,d)return {x=a or 0,y=b or 0,z=c or 0,w=d or 0}end
local function vec(a)return table.concat({a.x,a.y,a.z,a.w},",")end
local nodes,portraits
local function box(s,x,y,w,h,c)local n={pos=v(x,y),size=v(w,h),color=c};nodes[#nodes+1]=n;s.nodes[#s.nodes+1]=n;return n end
local function set(k)return function(n,a)n[k]=a end end
local mock=setmetatable({new_box_node=function(p,s)local n={pos=p,size=s};nodes[#nodes+1]=n;return n end,
 set_texture=set("texture"),play_flipbook=set("image"),set_position=set("pos"),set_size=set("size"),
 set_parent=set("parent"),set_scale=set("scale"),set_material=set("material"),set_color=set("color"),
 set=function(n,k,a)n[k]=a end,get_screen_position=function(n)return n.pos end,
 delete_node=function(n)assert(not n.deleted);n.deleted=true end
},{__index=function()return function()end end})
local function text(s,x,y,t,f,c)local n={pos=v(x,y),text=t,scale=f,color=c};nodes[#nodes+1]=n;s.nodes[#s.nodes+1]=n end
local function color(n)return n.color and (n.color.x and vec(n.color) or table.concat(n.color,",")) or "1,1,1,1" end
local function record(w,e,ww,hh,which)
 nodes,portraits={},{}
 local fact=assert(A.read(w,e));local u={box=box,text=text,colors=colors}
 u.origin_portrait=function(l,p,x,y,d,era,fit,year)
  assert(l==fact.portrait.line and p==fact.portrait.person and year==fact.before.year and not era)
  local n=assert(Portrait.draw(l,p,x,y,d,nil,fit,year));portraits[#portraits+1]=n;return n
 end
 u.local_portrait=function(z,l,ll,p,i,x,y,d,fit,era)
  assert(z==w and l==fact.portrait.line and ll==fact.portrait.local_line and p==fact.portrait.person and i==1 and not era)
  local n=assert(Portrait.draw_colony(z,l,ll,p,i,x,y,d,fit,nil));portraits[#portraits+1]=n;return n
 end
 local s={world=w,nodes={}}
 if which=="new"then assert(A.draw(s,e,ww*.5,hh*.5,ww,hh,u)) else assert(Art.draw(s,e,fact.to,ww*.5,hh*.5,ww,hh,fact.from,u))end
 assert(#portraits==(which=="new" and hh>=180 and 1 or 0))
 local plates=0
 for _,n in ipairs(nodes)do
  local x,y=n.pos.x,n.pos.y
  if n.material=="chronicle_plate" then plates=plates+1;print("PLATE",x,y,n.size.x,n.size.y,vec(n.plate_view),vec(n.plate_land))
  elseif n.text then
   local len=0 for _ in n.text:gmatch("[^\128-\191]")do len=len+1 end
   if which=="new"then assert(x-len*10.84375*n.scale*1.3*.5>=-1 and x+len*10.84375*n.scale*1.3*.5<=ww+1,n.text)end
   print("TEXT",x,y,n.text,n.scale,color(n))
  elseif n.image then print("SPRITE",x,y,n.size.x,n.size.y,n.texture,n.image,color(n),n.scale and n.scale.x or 1,"center")
  else print("BOX",x,y,n.size.x,n.size.y,color(n))end
 end
 assert(plates==2)
end
local real=A.draw
local function ordinary_list(w,e,width)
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
  if k=="scripts.chronicle_landscape_art"then return {draw=function(s,q,x,y,ww,hh,u)
   if not enabled then return false end
   local ok=A.draw(s,q,x,y,ww,hh,u);if ok and q.id==e.id then seen=seen+1 end;return ok
  end}end
  if k=="scripts.chronicle_situation_view" then return setmetatable({draw=blank},{__index=require(k)})end
  if k=="pixel.scene"then return {enabled=function()return false end}end
  if k=="scripts.chronicle_succession_art" or k=="scripts.chronicle_equipment_art" or k=="scripts.chronicle_engineering_art" then return {draw=function()return false end}end
  return require(k)
 end
 local draw=setfenv(assert(loadstring(body.."\nreturn draw_history")),env)()
 local _,total=E.Chronicle.page(w,0,"biosphere",4);local offset
 for i=0,total-1,4 do for _,q in ipairs(E.Chronicle.page(w,i,"biosphere",4))do if q.id==e.id then offset=i end end end
 assert(offset)
 local function run(on)
  enabled=on;nodes={};local s={world=w,world_index=1,view="history",paused=true,turn_clock=true,history_filter="biosphere",history_offset=offset,nodes={},buttons={}}
  draw(s,{width=width,height=540,margin=math.max(14,.018*width)})
  local out={}for _,b in ipairs(s.buttons)do out[#out+1]=table.concat({b.action,b.x or "",b.y or "",b.w or "",b.h or ""},":")end
  return table.concat(out,"|")
 end
 local vg,gg=vmath,gui;vmath,gui={vector4=v,vector3=v},mock
 assert(run(false)==run(true) and seen==1)
 vmath,gui=vg,gg
end
for _,t in ipairs{{3874973,206,271,207,159,93,"temperate_forest",1382308455},
                  {1047290,250,211,208,247,125,"desert",60656830,26}}do
 local w=assert(W.new_standard(t[1],true,true));local r=E.RNG.for_biosphere(w);while w.meta.year<t[2]do E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w)end
 end
 local e=assert(kept(w,t[3]));local p=assert(A.read(w,e));assert(p.before.id==t[4] and p.before.year==t[5] and e.region_id==t[6] and p.to==t[7]
  and p.portrait.person.portrait.k==t[8] and (p.population or nil)==t[9] and p.raw.year==e.year and p.raw.region_id==e.region_id)
 local stamp=assert(E.Save.boundary_stamp(w))
 local broken=copy(w);for i=#broken.planet.climate.biome_change_log,1,-1 do local q=broken.planet.climate.biome_change_log[i];if q.region_id==e.region_id and q.year==e.year then table.remove(broken.planet.climate.biome_change_log,i)end end
 assert(not A.read(broken,kept(broken,e.id)))
 broken=copy(w);broken.planet.climate.biome_change_log[#broken.planet.climate.biome_change_log+1]=copy(p.raw);assert(not A.read(broken,kept(broken,e.id)))
 broken=copy(w);for i=#broken.chronicle.entries,1,-1 do if broken.chronicle.entries[i].id==t[4]then table.remove(broken.chronicle.entries,i)end end
 assert(not A.read(broken,kept(broken,e.id)))
 broken=copy(w);broken.planet.map.regions[e.region_id].biome="ocean";local still=assert(A.read(broken,kept(broken,e.id)));assert(still.from==p.from and still.to==p.to and still.portrait.person.portrait.k==t[8])
 broken=copy(w)
 if p.portrait.local_line then
  for _,l in ipairs(require("scripts.colony_house_reader").lines(broken))do if l.id==p.portrait.local_line.id then l.colony.observer.person_id="missing" end end
 else
  for _,l in ipairs(F.lines(broken))do if l.id==p.portrait.line.id then l.founding.person_id="missing" end end
 end
 local scenery=assert(A.read(broken,kept(broken,e.id)));assert(not scenery.portrait and scenery.to==p.to and scenery.before.id==p.before.id)
 local vg,gg=vmath,gui;vmath={vector4=v,vector3=v};gui=mock;nodes={}
 local state={world=w,nodes={{sentinel=true}}};local ui={box=box,text=text,colors=colors}
 for _,z in ipairs{{179,152},{208,124},{349,287},{397,274}}do assert(not A.draw(state,e,0,0,z[1],z[2],ui) and #state.nodes==1 and #nodes==0)end
 ui.origin_portrait=function()return nil end;ui.local_portrait=ui.origin_portrait
 assert(not A.draw(state,e,0,0,397,287,ui) and #state.nodes==1 and state.nodes[1].sentinel)
 for _,n in ipairs(nodes)do assert(n.deleted)end
 vmath,gui=vg,gg
 for _,width in ipairs{960,1200}do
  ordinary_list(w,e,width)
  A.draw=function()return false end;local a,b,m=view(w,e,width,after);A.draw=real
  local j,c,n=view(w,e,width,after)
  assert(para(a)==para(j) and b==c and m~=n and n:find("ИЛЛЮСТРАЦИЯ ДВУХ ЗАПИСЕЙ · НЕ СНИМОК",1,true))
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
