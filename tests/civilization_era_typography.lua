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
 get_position=function(n)return n.position end,get_size=function(n)return n.size end,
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
local panel=assert(lookup(env.init,"draw_civilization_panel"))
local present=assert(lookup(env.init,"civilization_presentation"))
local geometry=assert(lookup(env.init,"get_geometry"))
local line=assert(lookup(env.init,"civilization_era_line"))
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
local function host(w,region)
 return {world=w,view="civilization",selected_region=region,world_index=1,nodes={},buttons={},
   dynamic_textures={},pixel_cache=Cache.new(96,4*1024*1024),map_layers={civilization="biome"},paused=true}
end
local tested=0;local min_stage,min_tech=math.huge,math.huge
local function verify_node(n,label,width,height,old)
 assert(n.text==label and not n.line_break and n.font=="default")
 local m=metrics(nil,n.text)
 local tw=m.width*n.scale.x;local th=m.height*n.scale.y
 assert(tw<=width-4+1e-8 and th<=height+1e-8)
 local scale=n.scale.x/1.3;assert(scale>=old-1e-8,label..":"..scale)
 tested=tested+1;return th,scale,tw
end
local function get(self,label)
 local n
 for _,v in ipairs(self.nodes)do
  if v.text==label and v.position.y>240 and v.position.y<355 then assert(not n,label);n=v end
 end
 return assert(n,label)
end
local function spaces(a,b)
 return math.abs(a.position.y-b.position.y)-(metrics(nil,a.text).height*a.scale.y+metrics(nil,b.text).height*b.scale.y)/2
end
-- First cover every real localized label these functions may produce, not
-- fabricated histories. Each is fed directly to the production single-line
-- typographic helper with the same widths and row heights as the live panel.
for _,w in ipairs({960,1200})do
 W=w;local self=host(E.WorldGen.generate(1),56)
 local g=geometry(self);local fw=g.side_width-22
 local function check(label,width,h,preferred,old)
  self.nodes={};local n=line(self,0,0,label,width,h,preferred,vec())
  local _,scale=verify_node(n,label,width,h,old)
  return scale
 end
 for _,v in ipairs(E.Technology.eras())do
  min_stage=math.min(min_stage,check(v.name,fw-48-15,16,.60,.49))
 end
 for _,v in ipairs(Tech.list)do
  min_tech=math.min(min_tech,check(v.name,fw-12,13.5,.53,.43))
 end
 for _,v in pairs(Tech.subsistence)do if v.innovation then
  min_tech=math.min(min_tech,check(v.technology,fw-12,13.5,.53,.43))
 end end
 check("ТЕКУЩАЯ ЭПОХА",fw-48-15,12,.46,.39)
 check("ОСВОЕННАЯ ТЕХНОЛОГИЯ",fw-12,11,.43,.34)
 check("ЭПОХА НЕ ЗАПИСАНА",fw-12,14,.47,.41)
 check("Нет записей об изобретениях",fw-12,13.5,.53,.43)
end
-- Genuine settlement cards from unmodified ordinary progression. Looking
-- and toggling the presentation map is read only; verify entire save stamp.
local routes={{1466206,114,75},{1466206,135,75},{87867631,223,95},{1780393,203,103},{15050,453,29}}
if arg and arg[1]=="filtration" then routes={routes[1]} end
for _,route in ipairs(routes)do
 local world=standard(route[1],route[2])
 local stamp=E.Save.boundary_stamp(world);local self=host(world,route[3])
 local c,living,settlement,society,region=present(self)
 assert(settlement and society and region and settlement.region_id==region.id)
 local era=assert(E.Technology.eras()[society.technology.era+1])
 local _,mastered=Readout.mastered(society)
 print("ACTUAL",world.meta.seed,world.meta.year,region.id,society.id,Names.society(world,society),era.name,mastered or "none")
 for _,w in ipairs({960,1200})do
  W=w;local g=geometry(self);local fw=g.side_width-22
  for _,view in ipairs({false,true})do
   self.nodes,self.buttons={},{}
   panel(self,g,c,living,settlement,region,view,society)
   local h,stage=get(self,"ТЕКУЩАЯ ЭПОХА"),get(self,era.name)
   local last=get(self,mastered or "Нет записей об изобретениях")
   local _,stage_scale=verify_node(stage,era.name,fw-48-15,16,.49)
   local _,last_scale=verify_node(last,last.text,fw-12,13.5,.43)
   verify_node(h,h.text,fw-48-15,12,.39);assert(spaces(h,stage)>3)
   if mastered then
    local lab=get(self,"ОСВОЕННАЯ ТЕХНОЛОГИЯ")
    verify_node(lab,lab.text,fw-12,11,.34)
    assert(spaces(stage,lab)>3 and spaces(lab,last)>.70)
   end
   assert(last.position.y-metrics(nil,last.text).height*last.scale.y/2>=g.height-202-51)
   assert(E.Save.boundary_stamp(world)==stamp)
   print("LAYOUT",W,view and "map" or "panorama",("%.3f %.3f"):format(stage_scale,last_scale),#self.nodes,#self.buttons)
  end
 end
end
print(("PASS %d labels, minimum scales %.3f era / %.3f technology"):format(tested,min_stage,min_tech))
