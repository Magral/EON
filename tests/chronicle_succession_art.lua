-- Two actual ordinary successions, no fabricated people, geography or state.
-- GUI primitives record source nodes, not native screenshots.
local E=require'scripts.eon';local W=require'scripts.world_slots';local V=require'scripts.chronicle_view'
local F=require'scripts.figures_reader';local A=require'scripts.chronicle_succession_art'
local Old=require'scripts.chronicle_evidence_art'
local Art=require'scripts.chronicle_art'
local Portrait=require'hybrid.figure_portrait'
local _,view,before,after=require('tests.chronicle_literary_view_probe')(E,V,F,'art',true)
local function copy(t)if type(t)~="table"then return t end;local o={}for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function kept(w,id)for _,e in ipairs(w.chronicle.entries)do if e.id==id then return e end end end
local function para(t)local a={}for i,z in ipairs(t)do a[i]=z.text end return table.concat(a,"|")end
local colors={panel={.06,.09,.13,1},panel_alt={.08,.12,.17,1},accent={.30,.75,.70,1},muted={.52,.68,.72,1},text={.80,.87,.88,1},selected={.96,.71,.37,1},border={.14,.28,.31,1}}
local function v(a,b,c,d)return {x=a or 0,y=b or 0,z=c or 0,w=d or 0}end
local function vec(a)return table.concat({a.x,a.y,a.z,a.w},",")end
local nodes,portraits
local function box(s,x,y,w,h,c)local n={pos=v(x,y),size=v(w,h),color=c};nodes[#nodes+1]=n;return n end
local function set(k)return function(n,a)n[k]=a end end
local mock=setmetatable({
 new_box_node=function(p,s)local n={pos=p,size=s};nodes[#nodes+1]=n;return n end,
 set_texture=set("texture"),play_flipbook=set("image"),set_position=set("pos"),set_size=set("size"),
 set_parent=set("parent"),set_scale=set("scale"),set_material=set("material"),set_color=set("color"),
 set=function(n,k,a)n[k]=a end,get_screen_position=function(n)return n.pos end
},{__index=function()return function()end end})
local function text(s,x,y,t,f,c)nodes[#nodes+1]={pos=v(x,y),text=t,scale=f,color=c}end
local function color(n)return n.color and (n.color.x and vec(n.color) or table.concat(n.color,",")) or "1,1,1,1" end
local function record(w,e,ww,hh,compact,which)
 nodes,portraits={},{}
 local ui={box=box,text=text,colors=colors,portrait=function(l,p,x,y,d,epoch,fit,year)
  assert(not epoch and p.first_seen==year and p.adult_year==year)
  local n=assert(Portrait.draw(l,p,x,y,d,nil,fit,year))
  assert(n.size.x<=fit.w+1 and n.size.y<=fit.h+1)
  portraits[#portraits+1]={person=p.id,year=year,image=n.image,key=p.portrait.k}
  return n
 end}
 local self={world=w,nodes={}}
 if which=="new" then assert(A.draw(self,e,ww*.5,hh*.5,ww,hh,ui))
 elseif compact then Art.record(self,e,e.source,ww*.5,hh*.5,ww,hh,ui,{})
 else
  -- Same pre-change single archive landscape without the new composition.
  local s=assert(Old.pick(w,e));local p=s.place
  assert(Art.draw(self,{source="archived_civic_biome",region_id=p.id},p.biome,ww*.5,hh*.5,ww,hh,nil,ui))
  box(self,ww*.5,22,ww,44,colors.panel)
  text(self,ww*.5,34,s.caption.." · "..p.year,.43,colors.text)
  text(self,ww*.5,21,"РЕГИОН "..p.id.." · СТЕПЬ",.39,colors.text)
  text(self,ww*.5,8,s.note,.35,colors.muted)
 end
 if which=="new" then
  assert(#portraits==(compact and 0 or 1))
  local d=assert(A.pick(w,e));if not compact then assert(portraits[1].person==d.old.person.id and portraits[1].year==d.old.place.year and portraits[1].key==d.old.person.portrait.k)end
  local texts={}
  for _,n in ipairs(nodes)do if n.text then
    local len=0 for _ in n.text:gmatch("[^\128-\191]")do len=len+1 end
    local est=len*10.84375*n.scale*1.3
    assert(n.pos.x-est*.5>=-1 and n.pos.x+est*.5<=ww+1,("caption overflow: %s %s %.1f"):format(e.id,n.text,est))
    texts[#texts+1]=n.text
  end end
  assert(table.concat(texts,"|"):find(tostring(d.collapse),1,true))
 end
 for _,n in ipairs(nodes)do
  local x,y=n.pos.x,n.pos.y
  if n.material=="chronicle_plate" then print("PLATE",x,y,n.size.x,n.size.y,vec(n.plate_view),vec(n.plate_land))
  elseif n.text then print("TEXT",x,y,n.text,n.scale,color(n))
  elseif n.image then print("SPRITE",x,y,n.size.x,n.size.y,n.texture,n.image,color(n),n.scale and n.scale.x or 1,"center")
  else print("BOX",x,y,n.size.x,n.size.y,color(n))end
 end
end
-- Exercise the ordinary actual list drawer with adjacent cards suppressed
-- equally, and compare the exact action IDs and their hit rectangles.
local source=assert(io.open("main/eon.gui_script")):read("*a")
local list=assert(source:match("(local function draw_history%(self, g%).-)local ARCHIVE_PORTRAIT_SIZE"))
local cut=assert(list:find('        elseif filter~="prologue" and event.kind=="revival"',1,true))
local tail=assert(list:find('        elseif filter~="prologue" and event.kind=="technology"',cut,true))
local blank=function()return {}end
local selected={}
local env=setmetatable({hash=function(v)return v end,EON=E,FiguresReader=F,ChronicleView=V,HISTORY_PAGE_SIZE=4,
 TurnUI=require "scripts.civilization_turn_ui",Navigation=require "scripts.ui_navigation",integer=tostring,
 vmath={vector4=blank},gui={set_pivot=blank},COLORS={},add_box=blank,add_text=blank,history_wrap=blank,
 current_chronicle_focus=function()end,read_society_milestone=blank,draw_society_milestone=blank,draw_disaster_impact=blank,
 history_site=function()end,history_landscape=function()end,ChronicleArt={record=blank},Story={names=require "scripts.species_names"},
 add_button=function(s,x,y,w,h,t,a)s.buttons[#s.buttons+1]={node={},action=a,x=x,y=y,w=w,h=h}end,
 draw_history_event=function(s,g,e)s.drawn=e.id end}, {__index=_G})
env.require=function(k)
 if k=="scripts.chronicle_situation_view" then return setmetatable({draw=blank},{__index=require(k)})end
 if k=="pixel.scene" then return {enabled=function()return false end}end
 if k=="scripts.chronicle_equipment_art" then return {draw=function()return false end}end
 if k=="hybrid.figure_portrait" then return setmetatable({draw=blank},{__index=require(k)})end
 if k=="scripts.chronicle_succession_art" then return {draw=function(s,e) if A.pick(s.world,e) then selected[#selected+1]=e.id;return true end end}end
 return require(k)
end
local list_new=setfenv(assert(loadstring(list.."\nreturn draw_history")),env)()
local list_old=setfenv(assert(loadstring(list:sub(1,cut-1)..list:sub(tail).."\nreturn draw_history")),env)()
local function actions(w,width,filter,offset,fn)
 selected={}
 local ui={world=w,world_index=1,view="history",paused=true,turn_clock=true,history_filter=filter,history_offset=offset,nodes={},buttons={}}
 fn(ui,{width=width,height=540,margin=math.max(14,.018*width)})
 local ids={}
 for _,b in ipairs(ui.buttons)do ids[#ids+1]=table.concat({b.action,b.x or "",b.y or "",b.w or "",b.h or ""},":")end
 return table.concat(ids,"|"),selected
end
for _,t in ipairs{{1780393,254,292,203,103,239,19,"Реиель"},{69651375,246,199,119,40,207,56,"Саиай"}}do
 local w=assert(W.new_standard(t[1],true,true));local r=E.RNG.for_biosphere(w);while w.meta.year<t[2]do E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w)end
 end
 local e=assert(kept(w,t[3]));local d=assert(A.pick(w,e));assert(d.old.place.year==t[4] and d.old.place.region_id==t[5] and d.collapse==t[6] and d.new.place.region_id==t[7] and d.old.person.name==t[8] and not d.new.person)
 local stamp=assert(E.Save.boundary_stamp(w))
 local broken=copy(w);kept(broken,d.old.entry.id).society_origin=nil;assert(not A.pick(broken,kept(broken,e.id)))
 local changed=copy(w);changed.planet.map.regions[t[5]].biome="ocean";changed.planet.map.regions[t[7]].biome="ocean"
 local proof=assert(A.pick(changed,kept(changed,e.id)));assert(proof.old.place.biome=="grassland" and proof.new.place.biome=="grassland")
 for _,width in ipairs{960,1200}do
  local offset
  local _,total=E.Chronicle.page(w,0,"civilization",4)
  for off=0,total-1,4 do for _,row in ipairs(E.Chronicle.page(w,off,"civilization",4))do if row==e then offset=off end end end
  assert(offset)
  local old,om=actions(w,width,"civilization",offset,list_old)
  local new,nm=actions(w,width,"civilization",offset,list_new)
  local hit=false;for _,id in ipairs(nm)do if id==e.id then hit=true end end
  assert(old==new and #om==0 and hit and new:find("history_event_"..e.id,1,true))
  local po,pm=actions(w,width,"prologue",0,list_old);local pn,pnmarks=actions(w,width,"prologue",0,list_new)
  assert(po==pn and #pm==0 and #pnmarks==0)
  local a,b,m=view(w,e,width,before);local j,c,n=view(w,e,width,after)
  assert(para(a)==para(j) and b==c and m~=n)
  for i,q in ipairs(j)do assert(q.x==a[i].x and q.y==a[i].y and q.w==a[i].w and q.scale==a[i].scale)end
  assert(n:find("origin-portrait:",1,true) and n:find("ПОРТРЕТ НЕ ПОДТВЕРЖДЁН",1,true))
  local vg,gg=vmath,gui;vmath={vector4=v,vector3=v};gui=mock
  for _,compact in ipairs{false,true}do
   local ww=compact and (width-2*math.max(14,.018*width)-42)/4-12 or math.min(width-2*math.max(14,.018*width),1060)*.43
   local hh=compact and 323*.47 or 287
   for _,which in ipairs{"old","new"}do
    print("SCENE",table.concat({t[1],e.id,width,tostring(compact),which},"/"),math.floor(ww+.5),math.floor(hh+.5),stamp)
    record(w,e,ww,hh,compact,which);print("END")
   end
  end
  vmath,gui=vg,gg
 end
 assert(stamp==E.Save.boundary_stamp(w));print("PASS",t[1],e.id,stamp);io.flush()
end
