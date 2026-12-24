-- Real ordinary worlds, real panel layout and labels. GUI/texture upload and
-- text metrics are mocked: 18 px eon_ui.ttf DejaVu Sans Mono at the project's
-- declared size has 10.84375 px advance and a 17+5 px ascent/descent in
-- FreeType/Pillow. Reserve an extra pixel of total width as a guard.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Turn=require "scripts.civilization_turn"
local Names=require "scripts.species_names"
local Tech=require "scripts.civic_technology_rules"
local Readout=require "scripts.era_panel_readout"
local Cache=require "visual_core.texture_cache"
hash=function(v)return v end
local function vec(x,y,z,w)return{x=x or 0,y=y or 0,z=z or 0,w=w or 0}end
vmath={vector3=vec,vector4=vec,quat_rotation_z=function(x)return x end}
sys={get_config_int=function(_,d)return d end}
socket={gettime=os.clock};package.loaded.socket=socket
msg={post=function()end}
local W=960
local function node(p,s)
 return {position=p,size=s,enabled=true}
end
local function setter(key)
 return function(n,v) assert(n and not n.deleted);n[key]=v end
end
local function glyphs(s)local n=0 for _ in s:gmatch("[%z\1-\127\194-\244][\128-\191]*")do n=n+1 end return n end
local function metrics(_,v)
 return {width=glyphs(v)*10.84375+1,height=22,max_ascent=17,max_descent=5}
end
resource={get_text_metrics=metrics}
gui=setmetatable({
 get_width=function()return W end,get_height=function()return 540 end,
 new_box_node=node,new_pie_node=node,new_text_node=function(p,t)local n=node(p,vec());n.text=t;return n end,
 new_texture=function()return true end,set_texture_data=function()return true end,delete_texture=function()end,
 delete_node=function(n)assert(not n.deleted);n.deleted=true end,
 get_screen_position=function(n)return n.position end,get_position=function(n)return n.position end,get_size=function(n)return n.size end,
 get_font_resource=function()return "eon_ui"end,
 set_position=setter("position"),set_size=setter("size"),set_color=setter("color"),set_scale=setter("scale"),
 set_enabled=setter("enabled"),set_texture=setter("texture"),set_layer=setter("layer"),
 set_material=setter("material"),set_text=setter("text"),set_font=setter("font"),set_line_break=setter("line_break"),
 set_pivot=setter("pivot")
},{__index=function()return function()end end})
local env=setmetatable({},{__index=_G})
setfenv(assert(loadfile("main/eon.gui_script")),env)()
local function lookup(fn,wanted,seen)
 seen=seen or {};if seen[fn]then return end;seen[fn]=true
 for i=1,200 do
  local k,v=debug.getupvalue(fn,i);if not k then break end
  if k==wanted then return v end
  if type(v)=="function" then local q=lookup(v,wanted,seen);if q then return q end end
 end
end
local panel=assert(lookup(env.init,"draw_technology_panel"))
local geometry=assert(lookup(env.init,"get_geometry"))
local Equip=require "scripts.epoch_equipment"
local Portrait=require "hybrid.figure_portrait"
local function standard(seed,least)
 local w=assert(Slots.new_standard(seed,true,true))
 while w.meta.year<least do
  local r=assert(Turn.start(w))
  while r.phase=="seeking" do w,r=Turn.advance_detached(w,function()return true end);assert(w,r)end
  if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
  elseif r.choice_kind=='community' then w=assert(Turn.resolve_community(w,r.choice_id,'delegate',function()return true end))end
 end
 return w
end
local function host(w,selected)
 return {world=w,view="technology",technology_selected=selected,world_index=1,nodes={},buttons={},
   dynamic_textures={},pixel_cache=Cache.new(96,4*1024*1024),map_layers={civilization="biome"},paused=true}
end
local function get(self,label)
 local n
 for _,v in ipairs(self.nodes)do
  if v.text==label then assert(not n,label);n=v end
 end
 return n
end
-- Genuine standard turns; no modified science level, invented outfit or
-- person. The two frames must show the same adult and the later one must
-- match this society's actually attained capability.
local routes={{1466206,142,"civilization_1",123,142},{3874973,182,"civilization_1",163,177}}
for _,r in ipairs(routes)do
 local w=standard(r[1],r[2])
 local stamp=E.Save.boundary_stamp(w)
 local societies=require("scripts.technology_provenance").societies(w)
 local chosen
 for i,v in ipairs(societies)do if v.id==r[3]then chosen=i end end
 local v=assert(societies[chosen])
 local self=host(w,chosen);local proof=assert(Equip.cached(self,v))
 assert(Equip.cached(self,v)==proof)
 local a,b=proof.rows[1],proof.rows[2]
 local _,label=Readout.mastered(v)
 assert(proof.line.society_id==v.id and proof.line.species_id==v.species_id)
 assert(a.year==r[4] and b.year==r[5] and proof.person.adult_year<=a.year)
 assert(b.outfit.style==label and Portrait.comparison_pair(proof.line,proof.person,a.outfit,b.outfit))
 for _,size in ipairs({960,1200})do
  W=size;self.nodes,self.buttons={},{};local g=geometry(self)
  local original=Portrait.draw; local calls={}
  Portrait.draw=function(l,p,x,y,d,outfit,fit,...)
      local node=original(l,p,x,y,d,outfit,fit,...)
      if l==proof.line then assert(node and p==proof.person); calls[#calls+1]={x=x,y=y,fit=fit,art=outfit} end
      return node
  end
  panel(self,g)
  Portrait.draw=original
  assert(#calls==2 and calls[1].art==a.outfit and calls[2].art==b.outfit)
  assert(calls[1].x+calls[1].fit.w/2<calls[2].x-calls[2].fit.w/2)
  assert(calls[1].y+calls[1].fit.h/2<311 and calls[1].fit.h>=140)
  assert(get(self,"КАК МЕНЯЛАСЬ ОСНАСТКА"))
  assert(get(self,"РЕКОНСТРУКЦИЯ ОСНАСТКИ ОБЩЕСТВА  ·  НЕ ЛИЧНЫЕ ДЕЙСТВИЯ"))
  assert(not get(self,"ПОСЕЛЕНИЕ СЕЙЧАС  ·  ИЛЛЮСТРАЦИЯ"))
  assert(E.Save.boundary_stamp(w)==stamp)
  print("ROUTE",r[1],w.meta.year,v.id,proof.person.id,a.year,b.year,size,
    Portrait.civic_image(proof.line,proof.person,a.outfit),Portrait.civic_image(proof.line,proof.person,b.outfit))
 end
 if r[1]==3874973 then
  for i,soc in ipairs(societies)do if soc.id=="civilization_3" then
   assert(not Equip.find(w,soc));self=host(w,i)
   panel(self,geometry(self));assert(get(self,"ПОСЕЛЕНИЕ СЕЙЧАС  ·  ИЛЛЮСТРАЦИЯ"))
   assert(not get(self,"КАК МЕНЯЛАСЬ ОСНАСТКА"))
  end end
 end
 assert(E.Save.boundary_stamp(w)==stamp)
end
print("PASS: actual paired equipment, no invented history; native GUI not tested")
