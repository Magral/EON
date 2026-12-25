-- Real ordinary populations; only the Defold GUI API is mocked. No framebuffer or GPU claims.
local function vec(x,y,z,w)return{x=x or 0,y=y or 0,z=z or 0,w=w or 0}end
vmath={vector3=vec,vector4=vec,quat_rotation_z=function(x)return x end};hash=function(x)return x end
socket={gettime=os.clock};package.loaded.socket=socket
sys={get_config=function(_,d)return d end,get_config_int=function(k,d)return k=="eon.pixel_globe" and 1 or d end}
local function read(p)local f=assert(io.open(p,'rb'));local s=f:read('*a');f:close();return s end
local function new(pt,size)return{pt=pt,size=size}end
local role_plate={producer=true,herbivore=true,omnivore=true,predator=true};local marked={}
gui=setmetatable({get_width=function()return 960 end,get_height=function()return 540 end,
 new_box_node=new,new_text_node=new,new_pie_node=new,get_screen_position=function(n)return n.pt end,
 set_position=function(n,p)n.pt=p end,set_texture=function(n,t)n.tex=t end,set_material=function(n,v)n.mat=v end,
 play_flipbook=function(n,k)assert(not (n.tex=="eon_art" and role_plate[k]),"diet icon substituted for species: "..tostring(k)) end,
 new_texture=function()return true end}, {__index=function()return function()end end})
resource={get_text_metrics=function(_,s)return{width=#s*6,height=18}end}
local slots=require"scripts.world_slots";local E=require"scripts.eon";local F=require"hybrid.story_fauna"
local ui=require"scripts.ui_chrome";local Identity=require"scripts.procedural_identity"
local epoch,rail,near,geom,portrait=assert(loadstring(read("main/eon.gui_script")..
 "\nreturn draw_technology_panel,draw_region_panel,nearby_species,get_geometry,add_species_portrait"))()
local draw=F.draw
F.draw=function(sp,seed,x,y,h,opt)
 local n=draw(sp,seed,x,y,h,opt)
 marked[#marked+1]={s=sp,id=n and F.shape(sp,seed),x=x,y=y}
 return n
end
for _,seed in ipairs{87867631,3874973}do
 local w=assert(slots.new_standard(seed,true,true));local stamp=E.Save.boundary_stamp(w)
 local s={world=w,world_index=1,nodes={},buttons={},view="technology",layer="biome",android=true,
  pixel_cache=require("visual_core.texture_cache").new(96,4*1024*1024),dynamic_textures={},biome_colors={}}
 for _,k in ipairs{'control','idle','selected'}do s.dynamic_textures['eon_ui_button_'..k]={revision=ui.REVISION}end
 for k,c in pairs(Identity.planet(w).biome_colors)do s.biome_colors[k]=vec(c[1],c[2],c[3],1)end
 local species={};for _,p in ipairs(w.planet.biosphere.species)do if not p.extinct and p.total_population>0 then species[#species+1]=p end end
 table.sort(species,function(a,b)return a.total_population>b.total_population or a.total_population==b.total_population and a.id<b.id end)
 marked={};epoch(s,geom(s));assert(#marked==3)
 for i=1,3 do assert(marked[i].s==species[i] and marked[i].id==F.shape(species[i],seed))end
 assert(species[1].role==species[2].role and marked[1].s.id~=marked[2].s.id)
 s.view='map';s.pixel_paint={cam={mode='ground'}}
 local found=false
 for i,r in ipairs(w.planet.map.regions)do
  s.selected_region=i;local rows=near(s)
  if #rows>1 then
   marked={};rail(s,geom(s));local j=0
   for _,m in ipairs(marked)do if m.y==102 then j=j+1;assert(m.s==rows[j].species and m.id==F.shape(m.s,seed)) end end
   assert(j==math.min(#rows,3));print('ORDINARY SPECIES MARKERS',seed,r.id,r.biome,j,marked[#marked].s.id);found=true;break
  end
 end
 assert(found and E.Save.boundary_stamp(w)==stamp)
 -- Negative control, not a purported natural species: no valid body from an arbitrary diet or name.
 local quiet,pictured=portrait(s,{id='unsupported-control',role='producer'},0,0,18,true,nil,{portrait=true,max_width=18})
 assert(not pictured and not quiet.tex and quiet.mat=='chronicle_plate')
end
F.draw=draw
