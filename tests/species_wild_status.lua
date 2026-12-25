-- Real ordinary modern Turn route at seed15050/year614; GUI calls are
-- recorded with source text/metrics, not a native Defold frame. An optional
-- local previously verified snapshot avoids repeating the same actual stop.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local Turn=require "scripts.civilization_turn"
local Names=require "scripts.species_names"
local Status=require "scripts.species_wild_status"
local O=require "scripts.observatory"
local ChronicleView=require "scripts.chronicle_view"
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
 set_pivot=setter("pivot"),play_flipbook=setter("image"),set_parent=setter("parent"),set_rotation=setter("rotation")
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
local panel=assert(lookup(env.init,"draw_tree"))
local geometry=assert(lookup(env.init,"get_geometry"))
local dossier=assert(lookup(env.init,"draw_species_panel"))
local region_panel=assert(lookup(env.init,"draw_region_panel"))
local action=assert(lookup(env.on_input,"apply_action"))
local draw_history=assert(lookup(env.init,"draw_history"))
local function snapshot(path)
 local f=assert(io.open(path,'rb'))
 local function get()
  local k=f:read(1)
  if k=='N' then return assert(tonumber(f:read('*l'))) elseif k=='S' then return assert(f:read(assert(tonumber(f:read('*l')))))
  elseif k=='Y' then return true elseif k=='F' then return false elseif k=='T' then local t={} for _=1,assert(tonumber(f:read('*l')))do local k=get();t[k]=get()end return t
  else error('invalid source snapshot tag '..tostring(k))end
 end
 local w=get();assert(not f:read(1));f:close();return w
end
local function ordinary()
 local w=assert(Slots.new_standard(15050,true,true))
 for i=1,160 do
  local t=assert(Turn.start(w));while t.phase=='seeking'do w,t=Turn.advance_detached(w,function()return true end);assert(w,t)end
  if t.choice_kind=='creator' then
   if w.meta.year==614 and w.creator.pending.id==39 and w.creator.pending.kind=='war' then return w end
   assert(E.Creator.choose(w,t.choice_id,'observe'));E.Chronicle.collect(w)
  elseif t.choice_kind=='community' then w=assert(Turn.resolve_community(w,t.choice_id,'delegate',function()return true end)) end
  assert(w.meta.year<=614)
 end
 error('missing exact ordinary stop')
end
local w=arg[1] and snapshot(arg[1]) or ordinary()
local stamp=assert(E.Save.boundary_stamp(w));assert(stamp=='14ba78d9' and w.meta.year==614 and w.meta.seed==15050)
local id='filter_feeder_s16';local species=w.planet.biosphere.species[16]
assert(species.id==id and species.extinct and species.total_population==0 and #species.populations==128)
for _,n in ipairs(species.populations)do assert(n==0)end
local town,society=E.Civilization.region(w,11)
assert(town.id=='settlement_11' and society.id=='civilization_3' and society.species_id==id and society.population>76 and society.population<77)
assert(Status.civil_survival(w,id))
assert(not Status.civil_survival(w,'stalker') and Names.find(w,'stalker').extinct)
assert(not Status.civil_survival(w,'filter_feeder') and not Names.find(w,'filter_feeder').extinct)
local event
for _,e in ipairs(w.chronicle.entries)do if e.id==447 then event=e end end
assert(event and event.year==497 and event.species_id==id and event.title=='Вымирание вида')
assert(Status.extinction_record(w,event) and ChronicleView.title(event,w)=='Вымирание дикой популяции')
assert(ChronicleView.detail(event,w):find('Общество этого вида существует сейчас (год 614)',1,true))
local rows,max=O.layer_values(w,'species',id);assert(#rows==128 and max==0)
for _,n in ipairs(rows)do assert(n==0)end
assert(O.region_summary(w,11,id).species_population==0 and #O.species_habitats(w,species)==0)
-- Malformed contradictory records cannot receive the special label.
species.populations[11]=.001
assert(not Status.civil_survival(w,id) and not Status.extinction_record(w,event))
assert(ChronicleView.title(event,w)==event.title)
species.populations[11]=0
local n=town.population;town.population=0;assert(not Status.civil_survival(w,id));town.population=n
assert(E.Save.boundary_stamp(w)==stamp)
local function host(sel,view)
 local colors={};for k in pairs(E.Biomes)do colors[k]=vec(.21,.44,.55,1)end
 return {world=w,view=view,selected_species=sel,tree_focus=false,tree_gallery=false,world_index=1,
  selected_region=11,layer='species',region_species_pinned=true,species_details=false,nodes={},buttons={},dynamic_textures={},
  pixel_cache=Cache.new(96,4*1024*1024),biome_colors=colors,map_layers={tree='biome',map='species'},paused=true,
  pixel_paint={cam={mode='orbit'}}}
end
local function labels(s)
 local text={};for _,n in ipairs(s.nodes)do if n.text then text[n.text]=n end end;return text
end
for _,ww in ipairs{960,1200}do
 W=ww
 local s=host(1,'settlement');s.settlement_region=11
 action(s,'founder_species_16');assert(s.view=='tree' and s.selected_species==16)
 local g=geometry(s);dossier(s,g);panel(s,g)
 local t=labels(s)
 local role=assert(t['ДИКАЯ ПОПУЛЯЦИЯ ИСЧЕЗЛА']);local present=assert(t['Общество существует сейчас'])
 assert(t['ДИКИЕ · УСЛ. ЕД.'] and t['ДИКИЕ ОБЛАСТИ'] and not t['ВЫМЕРШИЙ ВИД'])
 local stage
 for name,node in pairs(t)do if name:find('ОТДЕЛЕНИЕ · Г. ',1,true)==1 then stage=node end end
 assert(stage and role.position.x+metrics(nil,role.text).width*role.scale.x<stage.position.x-metrics(nil,stage.text).width*stage.scale.x)
 assert(metrics(nil,present.text).width*present.scale.x<g.side_width-20)
 local qualified=false;for name in pairs(t)do if name:find('ТУСКЛЫЕ: НЕТ ДИКИХ',1,true) then qualified=true end end;assert(qualified)
 s.nodes={};s.buttons={};s.species_details=true;dossier(s,g);t=labels(s)
 assert(t['ДИКАЯ ПОПУЛЯЦИЯ'] and t['Общество существует сейчас'])
 -- Actual old labels retained for another truly extinct taxon; living wild
 -- populations with their own society are also ordinary habitat dossiers.
 for _,sel in ipairs{6,4}do
  local q=host(sel,'tree');dossier(q,geometry(q));local u=labels(q)
  assert(not u['Общество существует сейчас'] and not u['ДИКАЯ ПОПУЛЯЦИЯ ИСЧЕЗЛА'])
  if sel==6 then assert(u['ВЫМЕРШИЙ ВИД'] and u['Вымерший вид']) end
 end
 local m=host(16,'map');region_panel(m,geometry(m));local u=labels(m)
 assert(u['Дикая численность'] and u['Вид в дикой среде'] and u['Диких здесь нет'])
 local h=host(16,'history');h.history_event=event.id;h.history_filter='all';h.history_offset=0
 draw_history(h,geometry(h));local l=labels(h)
 assert(l['Вымирание дикой популяции'])
 local found=false;for k in pairs(l)do if k:find('Общество этого вида существует сейчас (год 614)',1,true) then found=true end end;assert(found)
 assert(event.title=='Вымирание вида' and E.Save.boundary_stamp(w)==stamp)
 print('WILD/CIVIC',ww,stamp,'region11',society.population,'archive',event.id,event.year,'all wild fields zero')
end
print('PASS exact modern wild/civilization distinction: source UI routes, archive ID and historical title retained, all wild map values 0, contradictions rejected, unchanged state')
