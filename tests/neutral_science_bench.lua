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
 set_pivot=setter("pivot"),play_flipbook=setter("asset"),set=function(n,k,v)n[k]=v end,
 CLIPPING_MODE_STENCIL="stencil",set_clipping_mode=setter("clip"),set_clipping_visible=setter("clip_visible"),
 set_parent=function(n,p,keep)n.parent=p;n.keep=keep end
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

-- The ordinary route and source GUI are real. This is not a GPU/native frame.
local panel=assert(lookup(env.init,"draw_science_panel"))
local geometry=assert(lookup(env.init,"get_geometry"))
local Cards=require "scripts.epoch_visual_cards"
local function copy(t)
 if type(t)~="table" then return t end
 local out={} for k,v in pairs(t) do out[k]=copy(v) end return out
end
local files={}
sys.get_save_file=function(_,n)return n end
sys.save=function(k,v)files[k]=copy(v);return true end
sys.load=function(k)return copy(files[k])end
local world=assert(Slots.new_standard(87867631,true,true));local stops=0
repeat
 local r=assert(Turn.start(world));stops=stops+1
 while r.phase=="seeking" do world,r=Turn.advance_detached(world,function()return true end);assert(world,r)end
 if r.choice_kind=="creator" then assert(E.Creator.choose(world,r.choice_id,"observe"));E.Chronicle.collect(world)
 elseif r.choice_kind=="community" then world=assert(Turn.resolve_community(world,r.choice_id,"delegate",function()return true end))end
until world.meta.year>=262
assert(world.meta.year==262 and stops==30 and E.Save.boundary_stamp(world)=="2a19ddd3")
assert(Slots.save(1,world));world=assert(Slots.load(1))
assert(E.Save.boundary_stamp(world)=="2a19ddd3")
local active={}
for _,v in ipairs(world.civilization.societies)do if not v.extinct and v.population>0 then active[#active+1]=v end end
table.sort(active,function(a,b)return a.id<b.id end)
local selected
for i,v in ipairs(active)do if v.id=="civilization_1" then selected=i end end
local v=assert(active[selected])
local function info()
 local s=assert(E.Science.summary(world,v.id))
 for _,f in ipairs(s.fields) do if f.id=="energy" then return s,f end end
end
local s,focus=info()
assert(s.focus=="energy" and not focus.year and Cards.energy_research(world,v,s,focus))
local local_town,eligible=nil,{}
for _,town in ipairs(world.civilization.settlements)do
 if town.civilization_id==v.id and town.science and town.science.institute==2 and town.science.focus=="energy" then
  eligible[#eligible+1]=town
  if town.region_id==95 then local_town=town end
 end
end
assert(local_town and local_town.id=="settlement_1")
local function host()
 return {world=world,view="science",technology_selected=selected,world_index=1,nodes={},buttons={},
   dynamic_textures={},pixel_cache=Cache.new(96,4*1024*1024),map_layers={civilization="biome"},paused=true}
end
local function run()
 local h=host();panel(h,geometry(h));return h
end
local caption="УСЛОВНЫЙ ОБРАЗ ИССЛЕДОВАНИЯ"
local progress="Готовность · "..string.format("%.0f",focus.progress*100).."%"
local function inspect(h)
 local art,labels,words,actions=nil,{},{},{}
 for _,n in ipairs(h.nodes)do
  if n.texture=="neutral_science_bench"then assert(not art);art=n end
  if n.text then words[n.text]=(words[n.text] or 0)+1;labels[n.text]=n end
 end
 for _,b in ipairs(h.buttons)do actions[#actions+1]=b.action..":"..b.node.position.x..":"..b.node.position.y end
 return art,labels,words,table.concat(actions,"|")
end
local function bounds(n)
 local x,y=n.position.x,n.position.y
 local w,h
 if n.text then w,h=metrics(nil,n.text).width*n.scale.x,22*n.scale.y
 else w,h=n.size.x,n.size.y end
 return x-w*.5,x+w*.5,y-h*.5,y+h*.5
end
local function no_overlap(a,b)
 local l,r,bm,t=bounds(a);local L,R,B,T=bounds(b)
 assert(r<=L or R<=l or t<=B or T<=bm,"overlap: "..tostring(b.text))
end
for _,width in ipairs{960,1200}do
 W=width
 local art,labels,words,actions=inspect(run())
 assert(art and art.asset=="neutral_measurement_bench" and labels[caption])
 assert(math.abs(art.size.x/art.size.y-320/211)<1e-8 and art.size.x>=96 and art.size.y>=60)
 assert(labels["ПРИОРИТЕТ ОБЩЕСТВА"] and labels[focus.name] and labels[progress])
 for _,key in ipairs{caption,"ПРИОРИТЕТ ОБЩЕСТВА",focus.name,progress}do no_overlap(art,labels[key])end
 no_overlap(labels[caption],labels[progress]);no_overlap(labels["ПРИОРИТЕТ ОБЩЕСТВА"],labels[focus.name])
 local previous=Cards.energy_research;Cards.energy_research=function()return false end
 local old,_,oldwords,oldactions=inspect(run());Cards.energy_research=previous
 assert(not old and not oldwords[caption] and actions==oldactions)
 assert(words[caption]==1);words[caption]=nil
 for key,n in pairs(oldwords)do assert(words[key]==n,key)end
 for key,n in pairs(words)do assert(oldwords[key]==n,key)end
 print("SOURCE GUI",width,art.position.x,art.position.y,art.size.x,art.size.y,
   labels[caption].scale.x,labels[progress].scale.x,actions)
end
local function negative(t,k,value)
 local old=t[k];t[k]=value
 local i,f=info();assert(not Cards.energy_research(world,v,i,f),k)
 local art,words=inspect(run());assert(not art and not words[caption],k)
 t[k]=old
end
local function negative_towns(k,value)
 local old={}
 for i,town in ipairs(eligible)do old[i]=town.science[k];town.science[k]=value end
 local i,f=info();assert(not Cards.energy_research(world,v,i,f),k)
 local art,words=inspect(run());assert(not art and not words[caption],k)
 for i,town in ipairs(eligible)do town.science[k]=old[i] end
end
negative_towns("institute",1)
negative_towns("focus","biology")
negative(v.science,"energy_supply",0)
negative(v.science,"energy_demand",0)
negative(v.science,"focus","engineering")
negative(v.science.discoveries,"energy",262)
assert(E.Save.boundary_stamp(world)=="2a19ddd3")
print("ORDINARY ENERGY ART",world.meta.year,local_town.region_id,stops,E.Save.boundary_stamp(world),"PASS")
