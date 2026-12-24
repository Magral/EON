-- Real ordinary worlds, real locally selected species and painted atlas regions.
-- GUI/texture upload and text metrics only are mocked; this is not a screenshot.
local function vec(x,y,z,w)return{x=x or 0,y=y or 0,z=z or 0,w=w or 0}end
vmath={vector3=vec,vector4=vec,quat_rotation_z=function(x)return x end};hash=function(x)return x end
socket={gettime=os.clock};package.loaded.socket=socket
local pixel_enabled=1
sys={get_config=function(_,d)return d end,get_config_int=function(k,d)return k=="eon.pixel_globe" and pixel_enabled or d end}
local function read(p)local f=assert(io.open(p,'rb'));local s=f:read('*a');f:close();return s end
local function new(pt,size)return{pt=pt,size=size}end
local width=960
gui=setmetatable({get_width=function()return width end,get_height=function()return 540 end,
 new_box_node=new,new_text_node=function(pt,text)local n=new(pt,vec());n.text=text;return n end,new_pie_node=function(pt,size)local n=new(pt,size);n.pie=true;return n end,
 get_screen_position=function(n)return n.pt end,set_position=function(n,p)n.pt=p end,
 set_texture=function(n,t)n.tex=t end,set_material=function(n,v)n.mat=v end,
 set_inner_radius=function(n,v)n.inner=v end,play_flipbook=function(n,k)n.flip=k end,
 set_scale=function(n,v)n.scale=v end,set_color=function(n,v)n.color=v end,
 set_parent=function(n,p)n.parent=p end,set_rotation=function(n,v)n.rotation=v end,
 new_texture=function()return true end,set_texture_data=function()return true end}, {__index=function()return function()end end})
local function glyphs(s)local n=0 for _ in s:gmatch("[%z\1-\127\194-\244][\128-\191]*")do n=n+1 end return n end
resource={get_text_metrics=function(_,s)return{width=glyphs(s)*12.05,height=24}end}
local slots=require"scripts.world_slots";local E=require"scripts.eon";local F=require"hybrid.story_fauna"
local ui=require"scripts.ui_chrome";local Identity=require"scripts.procedural_identity";local Names=require"scripts.species_names"
local Turn=require"scripts.civilization_turn"
local rail,near,geom,fit,index_at,act,draw_map=assert(loadstring(read("main/eon.gui_script")..
 "\nreturn draw_region_panel,nearby_species,get_geometry,local_portrait_rail_fit,region_species_index,apply_action,draw_map"))()
local marked={}
local original=F.draw
F.draw=function(sp,seed,x,y,h,opt)
 local n=original(sp,seed,x,y,h,opt)
 marked[#marked+1]={s=sp,id=n and F.shape(sp,seed),x=x,y=y,h=h,opts=opt,node=n}
 return n
end
local function standard(seed,least)
 local w=assert(slots.new_standard(seed,true,true))
 while w.meta.year<least do
  local r=assert(Turn.start(w))
  while r.phase=="seeking" do w,r=Turn.advance_detached(w,function()return true end);assert(w,r)end
  if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
  elseif r.choice_kind=='community' then w=assert(Turn.resolve_community(w,r.choice_id,'delegate',function()return true end))end
 end
 return w
end
local function host(w,region,mode)
 local s={world=w,world_index=1,nodes={},buttons={},view="map",layer="biome",
  pixel_cache=require("visual_core.texture_cache").new(96,4*1024*1024),dynamic_textures={},biome_colors={},
  selected_region=region,pixel_paint={cam={mode=mode}},paused=true,map_layers={map="biome"}}
 for _,k in ipairs{'control','idle','selected'}do s.dynamic_textures['eon_ui_button_'..k]={revision=ui.REVISION}end
 for k,c in pairs(Identity.planet(w).biome_colors)do s.biome_colors[k]=vec(c.r,c.g,c.b,1)end
 return s
end
local function scan(s)
 local found={}
 for _,v in ipairs(s.buttons)do
  local k=v.action:match("^local_species_(%d+)$");if k then found[#found+1]={id=tonumber(k),node=v.node}end
 end
 return found
end
local function almost(a,b)return math.abs(a-b)<1e-8 end
local cases=0;local min_gain,max_gain=math.huge,0;local part_cases=0
local function orbit(w,region)
 local stamp=E.Save.boundary_stamp(w)
 for _,ww in ipairs({960,1200})do
  width=ww
  local s=host(w,region,"orbit");local rows=near(s);assert(#rows>=2)
  for _,item in ipairs(rows)do assert(item.species.role~="producer")end
  local g=geom(s);marked={};rail(s,g)
  local buttons=scan(s)
  assert(#buttons==math.min(#rows,3))
  local d=math.min(35,(g.side_width+18-12-10)/#buttons-12)
  local count=0
  for _,m in ipairs(marked)do if m.y==136.5 then
   count=count+1
   local tile=buttons[count];local item=rows[count]
   assert(tile and tile.id==item.index and item.species==m.s and m.node and m.id==F.shape(m.s,w.meta.seed))
   local button=tile.node;local node=m.node
   assert(almost(button.pt.x,m.x) and button.pt.y==122 and button.size.y==66)
   local ring
   for _,n in ipairs(s.nodes)do if n.pie and almost(n.pt.x,m.x) and n.pt.y==136.5 then ring=n;break end end
   assert(ring and ring.size.y==d+2 and almost(ring.inner,ring.size.x*.5-1))
   assert(ring.size.x<=button.size.x-5+1e-8)
   local _,ratio,_,_,parts=F.shape(m.s,w.meta.seed)
   local oldw=math.min(d*.92*ratio,d*.91)
   local oldh=oldw/ratio
   if parts then
    part_cases=part_cases+1;assert(almost(oldw,node.size.x) and almost(oldh,node.size.y))
    assert(almost(ring.size.x,d+2))
   else
    assert(almost(node.size.x/node.size.y,ratio) and node.size.x>=oldw-1e-8 and node.size.y>=oldh-1e-8)
    -- Full native atlas rectangle stays inside the same card and above the
    -- same text band, even if its opaque pixels extended to every edge.
    assert(node.size.x+4<=ring.size.x+1e-8 and node.size.x<=button.size.x-9+1e-8)
    assert(node.pt.y+node.size.y*.5<=button.pt.y+33 and node.pt.y-node.size.y*.5>=112+24*.44*1.2*.5)
    local gain=node.size.x/oldw
    min_gain,max_gain=math.min(min_gain,gain),math.max(max_gain,gain)
    print("PORTRAIT",w.meta.seed,w.meta.year,region,ww,Names.display(w.meta.seed,m.s),("%.2fx%.2f -> %.2fx%.2f"):format(oldw,oldh,node.size.x,node.size.y))
   end
   cases=cases+1
  end end
  assert(count==#buttons)
  -- Those very same species still have the original compact ground rail.
  s=host(w,region,"ground");marked={};rail(s,geom(s));local j=0
  for _,m in ipairs(marked)do if m.y==102 then
   j=j+1;assert(m.s==rows[j].species and m.opts.max_width==18)
  end end
  assert(j==#buttons and stamp==E.Save.boundary_stamp(w))
 end
end
local fresh=standard(1466206,0)
orbit(fresh,56)
local ocean=standard(87867631,222)
local function valid_region(w,r,want)
 local s=host(w,r,"orbit");local rows=near(s);if #rows<2 then return false end
 if not want then return true end
 for i=1,math.min(3,#rows)do local _,_,_,_,plan=F.shape(rows[i].species,w.meta.seed);if plan then return true end end
end
local region=valid_region(ocean,28) and 28
if not region then for i,r in ipairs(ocean.planet.map.regions)do if r.biome=="ocean" and valid_region(ocean,i)then region=i;break end end end
assert(region);orbit(ocean,region)
-- The existing ordinary Android fallback fixture (same seed and route).
-- r74 has abundant producers but no animal population above display threshold.
local legacy=assert(slots.new_standard(1466206,false))
local rng=E.RNG.for_biosphere(legacy)
while legacy.meta.year<125 or legacy.planet.climate.season_index~=1 do
 local pending=legacy.creator.pending
 E.Biosphere.season_step(legacy,rng);legacy.rng_states.biosphere=rng:get_state()
 if not pending and legacy.creator.pending then
  for _,option in ipairs(E.Creator.options(legacy,legacy.creator.pending))do
   if option.cost==0 or legacy.creator.influence>=option.cost then
    assert(E.Creator.choose(legacy,legacy.creator.pending.id,option.id));E.Chronicle.collect(legacy);break
   end
  end
 end
end
assert(legacy.meta.year==125 and legacy.planet.map.regions[74].biome=="rainforest")
local checkpoint=E.Save.boundary_stamp(legacy)
local producer,amount
for i,sp in ipairs(legacy.planet.biosphere.species)do
 local p=(sp.populations or {})[74] or 0
 if not sp.extinct then
  if sp.role=="producer" and (not amount or p>amount) then producer,amount=i,p
  else if sp.role~="producer" then assert(p<=.5) end end
 end
end
assert(producer and amount>.5)
local function text_found(s,t)
 for _,n in ipairs(s.nodes)do if n.text==t then return true end end
end
local function producer_card()
 for _,m in ipairs(marked)do
  if m.s and m.s.role=="producer" and (m.y==143 or m.y==136.5 or m.y==102) then return true end
 end
 return false
end
for _,ww in ipairs({960,1200})do
 width=ww
 local s=host(legacy,74,"orbit");s.pixel_paint=nil;pixel_enabled=0 -- actual fallback card
 s.selected_species=producer;s.region_species_pinned=true
 marked={};rail(s,geom(s))
 assert(not producer_card() and #scan(s)==0 and #near(s)==0 and text_found(s,"Местные животные"))
 assert(s.selected_species==producer and s.region_species_pinned==true)
 assert(index_at(s,false)==producer, "full panorama keeps actual local dominant producer")
 assert(index_at(s,true)==nil)
 local same=s.selected_species
 act(s,"local_species_"..producer)
 assert(s.selected_species==same,"stale producer button did not stay inert")
 act(s,"species_next")
 assert(legacy.planet.biosphere.species[s.selected_species].role~="producer")
 s.selected_species=producer;s.layer="species";s.nodes={};s.buttons={};marked={}
 rail(s,geom(s));assert(producer_card() and s.selected_species==producer)
 s.layer="migration";s.nodes={};s.buttons={};marked={}
 rail(s,geom(s));assert(producer_card() and s.selected_species==producer)
 s.layer="temperature";s.nodes={};s.buttons={};marked={}
 rail(s,geom(s));assert(not producer_card() and s.selected_species==producer)
 s.layer="biome";s.history_visit=true;s.nodes={};s.buttons={};marked={}
 rail(s,geom(s));assert(producer_card() and s.selected_species==producer)
 assert(E.Save.boundary_stamp(legacy)==checkpoint)
 print("FAUNA-ONLY MAP CARD",legacy.meta.seed,legacy.meta.year,74,ww,amount,checkpoint)
end
pixel_enabled=1
-- Real sapient plant society still has its separately labelled settlement
-- resident and settlement action. Only the wild cards in the same scene
-- are filtered; no invented body or claim of a confirmed portrait.
local civic
for _,town in ipairs(ocean.civilization.settlements or {})do
 local t,s=E.Civilization.region(ocean,town.region_id)
 if t and s and not s.extinct then
  for _,sp in ipairs(ocean.planet.biosphere.species)do
   if sp.id==s.species_id and sp.role=="producer" then civic=t.region_id;break end
  end
 end
 if civic then break end
end
assert(civic,"existing mature fixture lacked an actual sapient producer community")
for _,ww in ipairs({960,1200})do
 width=ww;local s=host(ocean,civic,"ground");marked={}
 rail(s,geom(s))
 assert(text_found(s,"ЖИТЕЛИ ПОСЕЛЕНИЯ") and not producer_card())
 local found=false
 for _,b in ipairs(s.buttons)do if b.action=="settlement_local" then found=true;break end end
 assert(found)
 print("CIVIC PRODUCER RETAINED",ocean.meta.seed,ocean.meta.year,civic,ww)
end

-- Sizing-only negative controls (not purported in-world taxa): the known
-- multipart branch and a missing shape are both left exactly at the old cap.
-- No such composed body appeared in the two matching ordinary frames.
for _,tw in ipairs{83.4,110,164}do
 for _,shape in ipairs{{2.8,true},{false,false}}do
  local pw,rim=fit(35,tw,shape[1],shape[2])
  assert(almost(pw,35*.91) and rim==37)
 end
end
print("PASS sizing-only negative controls: multipart / missing body retain original frame")
F.draw=original
print(("PASS %d actual orbit cards in both widths; %d natural multipart portraits encountered; width gain %.3f..%.3f x, compact ground unchanged"):format(cases,part_cases,min_gain,max_gain))
