-- Real model records and two ordinary GUI-list widths. GUI primitives are
-- recorded; the renderer assets and portrait material recipe stay genuine.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local V=require "scripts.chronicle_view"
local A=require "scripts.chronicle_equipment_art"
local F=require "scripts.figures_reader"
local Portrait=require "hybrid.figure_portrait"
local src=assert(io.open("main/eon.gui_script")):read("*a")
local body=assert(src:match("(local function draw_history%(self, g%).-)local ARCHIVE_PORTRAIT_SIZE"))
local cut=assert(body:find('        elseif filter~="prologue" and event.kind=="technology"',1,true))
local tail=assert(body:find('        elseif event.source=="speciation" or event.source=="biome"',cut,true))
local marks,buttons,paint,caption={}, {}, {}, {}
local function blank()return {}end
local function vec(...)return {...}end
vmath={vector4=vec};gui={set_material=blank,set=blank}
local function box(s,x,y,w,h,c)return {}end
local function text(s,x,y,t,f,c)
 if t=="ОСНАСТКА ОБЩЕСТВА" or t=="РЕКОНСТР. · АВТОР НЕИЗВЕСТЕН" then caption[#caption+1]=t end
 return {}
end
local ui={box=box,text=text,colors={}}
local env=setmetatable({hash=function(v)return v end,EON=E,FiguresReader=F,ChronicleView=V,HISTORY_PAGE_SIZE=4,
 TurnUI=require "scripts.civilization_turn_ui",Navigation=require "scripts.ui_navigation",integer=tostring,
 vmath=vmath,gui={set_pivot=blank},COLORS={},add_box=box,add_text=text,history_wrap=blank,
 current_chronicle_focus=function()end,read_society_milestone=blank,draw_society_milestone=blank,draw_disaster_impact=blank,
 history_site=function()end,history_landscape=function()end,ChronicleArt={record=blank},Story={names=require "scripts.species_names"},
 add_button=function(s,x,y,w,h,t,a)s.buttons[#s.buttons+1]={node={},action=a,x=x,y=y,w=w,h=h}end,
 draw_history_event=function(s,g,e)s.drawn=e.id end}, {__index=_G})
env.require=function(k)
 if k=="scripts.chronicle_engineering_art" then return {draw=function()return false end}end
 if k=="scripts.chronicle_situation_view" then return setmetatable({draw=blank},{__index=require(k)})end
 if k=="pixel.scene" then return {enabled=function()return false end}end
 if k=="scripts.chronicle_succession_art" then return {draw=function()return false end}end
 if k=="scripts.chronicle_equipment_art" then
  return {draw=function(s,e,x,y,w,h,u)
   local ok=A.draw(s,e,x,y,w,h,u)
   if ok then marks[#marks+1]=e.id end
   return ok
  end}
 end
 return require(k)
end
local after=setfenv(assert(loadstring(body.."\nreturn draw_history")),env)()
local before=setfenv(assert(loadstring(body:sub(1,cut-1)..body:sub(tail).."\nreturn draw_history")),env)()
local original=Portrait.draw
local real_nodes={}
local function v(x,y,z,w)return{x=x or 0,y=y or 0,z=z or 0,w=w or 0}end
local function new_node(p,s)local n={pos=p,size=s};real_nodes[#real_nodes+1]=n;return n end
local function set(k)return function(n,a)n[k]=a end end
local realgui=setmetatable({
 new_box_node=new_node, set_texture=set("texture"),play_flipbook=set("image"),set_position=set("pos"),set_size=set("size"),
 set_parent=set("parent"),set_scale=set("scale"),set_material=set("material"),set_color=set("color"),
 get_screen_position=function(n)return n.pos end
},{__index=function()return blank end})
Portrait.draw=function(line,p,x,y,d,look,fit,year)
 if not look then return {} end
 assert(fit.citizen and fit.h==d and fit.w>0 and look.year==year and p.adult_year<year and (not p.death_year or p.death_year>year))
 local image=assert(Portrait.civic_image(line,p,look))
 local vg,gg=vmath,gui;vmath={vector3=v,vector4=v};gui=realgui;real_nodes={}
 local root=assert(original(line,p,x,y,d,look,fit,year))
 vmath,gui=vg,gg
 local overlays,base=0
 for _,n in ipairs(real_nodes)do if n.image==image then overlays=overlays+1
  if n.parent and n.parent.image and n.parent.image~=image then base=n.parent end
 end end
 assert(overlays>=1 and base,"Actual equipment was not mounted: "..image)
 assert(base.size.x<=fit.w+1 and base.size.y<=fit.h+1,"Portrait escapes compact inset")
 paint[#paint+1]={id=look.source,name=p.name,asset=image,x=x,y=y,w=fit.w,h=fit.h,year=year}
 for _,n in ipairs(real_nodes)do
  if n.image then print("SOURCE",look.source,year,n.image,n.pos.x,n.pos.y,n.size.x,n.size.y,n.parent and n.parent.image or "-",n.scale and n.scale.x or 1) end
 end
 return root
end
local function copy(t)if type(t)~="table"then return t end;local o={}for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function inspect(w,width,filter,offset,fn)
 marks,caption,paint={},{},{}
 local s={world=w,world_index=1,view="history",paused=true,turn_clock=true,history_filter=filter,history_offset=offset,nodes={},buttons={}}
 fn(s,{width=width,height=540,margin=math.max(14,.018*width)})
 local actions={}
 for _,b in ipairs(s.buttons)do actions[#actions+1]=table.concat({b.action,b.x or "",b.y or "",b.w or "",b.h or ""},":")end
 return table.concat(actions,"|"),marks,paint,caption
end
local count=0
for _,target in ipairs{{3874973,182},{1466206,180},{69651375,246},{1047290,180}}do
 local seed=target[1];local w=assert(Slots.new_standard(seed,true,true));local r=E.RNG.for_biosphere(w)
 while w.meta.year<target[2]do E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w)end
 end
 local stamp=assert(E.Save.boundary_stamp(w))
 local _,total=E.Chronicle.page(w,0,"civilization",4)
 local tested=0
 for offset=0,total-1,4 do
  local entries=E.Chronicle.page(w,offset,"civilization",4)
  local expected={}
  for _,e in ipairs(entries)do local s=A.pick(w,e);if s then
   assert(s.look.source==e.id and s.look.material_source==e.id and s.look.style==e.detail and s.when.year==e.year)
   expected[#expected+1]=e.id
   if tested<3 then
    local broken=copy(w);local event
    for _,q in ipairs(broken.chronicle.entries)do if q.id==e.id then event=q end end
    for i=#broken.civilization.events,1,-1 do local q=broken.civilization.events[i];if q.kind=="technology" and q.civilization_id==e.society_id and q.year==e.year then table.remove(broken.civilization.events,i)end end
    assert(not A.pick(broken,event),"native record lost")
   end
  end end
  if #expected>0 then
   for _,width in ipairs{960,1200}do
    local a,old=inspect(w,width,"civilization",offset,before)
    local b,got,drawn,labels=inspect(w,width,"civilization",offset,after)
    assert(a==b and #old==0 and table.concat(expected,",")==table.concat(got,",") and #drawn==#got and #labels==#got*2)
    for i,s in ipairs(drawn)do
     assert(s.id==got[i]);print("MINIATURE",seed,w.meta.year,width,offset,s.id,s.year,s.name,s.asset,s.x,s.y,s.w,s.h)
    end
   end
   tested=tested+#expected;count=count+#expected
  end
 end
 for _,width in ipairs{960,1200}do
  local a,m=inspect(w,width,"prologue",0,before);local b,n=inspect(w,width,"prologue",0,after)
  assert(a==b and #m==0 and #n==0)
 end
 assert(tested>0 and stamp==E.Save.boundary_stamp(w));print("WORLD",seed,tested);io.flush()
end
Portrait.draw=original
assert(count>=12);print("PASS",count)
