io.stdout:setvbuf("no")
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
local Board=require "scripts.lineage_board"
local Fauna=require "hybrid.story_fauna"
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
-- Reproduce previous visible membership, independently of new board.
local function before(bio,selected,focus)
 local all,by_id={},{}
 for _,s in ipairs(bio.species)do all[#all+1]=s;by_id[s.id]=s end
 table.sort(all,function(a,b)local ay,by=a.origin_year or 0,b.origin_year or 0;return ay<by or ay==by and a.id<b.id end)
 local function root(i) local seen={};while i.parent_species_id and by_id[i.parent_species_id] and not seen[i.id] do seen[i.id]=true;i=by_id[i.parent_species_id] end;return i.id end
 local visible,seen={},{}
 local limit=focus and 8 or 14
 local gen=selected.generation or 0;local first=math.max(0,gen-1);local last=first+2
 local function include(i)
  local visited={}
  while i and #visible<limit and not visited[i.id] do
   local level=i.generation or 0;if focus and (level<first or level>last) then break end
   visited[i.id]=true
   if not seen[i.id] then visible[#visible+1]=i;seen[i.id]=true end
   i=by_id[i.parent_species_id]
  end
 end
 include(selected)
 if focus then
  local candidates={}
  for _,i in ipairs(all)do local l=i.generation or 0;if l>=first and l<=last and root(i)==root(selected)then candidates[#candidates+1]=i end end
  local function rank(i)
   if i.parent_species_id==selected.id then return 0 end
   if selected.parent_species_id and i.parent_species_id==selected.parent_species_id then return 1 end
   return 2+math.abs((i.generation or 0)-gen)
  end
  table.sort(candidates,function(a,b)
   local ar,br=rank(a),rank(b);if ar~=br then return ar<br end
   if not not a.extinct~=not not b.extinct then return not a.extinct end;return a.id<b.id
  end)
  for _,i in ipairs(candidates)do include(i);if #visible>=limit then break end end
 else for i=math.max(1,#all-7),#all do include(all[i]);if #visible>=limit then break end end end
 return seen
end
local function host(w,sel,focus,gallery)
 local colors={}
 for k in pairs(E.Biomes)do colors[k]=vec(.21,.44,.55,1)end
 return {world=w,view="tree",selected_species=sel,tree_focus=focus,tree_gallery=gallery,
  world_index=1,species_details=true,nodes={},buttons={},dynamic_textures={},pixel_cache=Cache.new(96,4*1024*1024),
  biome_colors=colors,map_layers={tree="biome"},paused=true}
end
local function overlap(a,b)
 return math.abs(a.position.x-b.position.x)<(a.size.x+b.size.x)*.5-.001
  and math.abs(a.position.y-b.position.y)<(a.size.y+b.size.y)*.5-.001
end
-- Selected filterer: the old 14 targets remain; a later confirmed split
-- outside that overview leads through the existing focus control.
for _,year in ipairs({117,134})do
 local w=standard(1466206,year)
 local bio=w.planet.biosphere;local idx
 for i,s in ipairs(bio.species)do if s.id=="filter_feeder" then idx=i end end
 local graph=Board.graph(bio);local cid="filter_feeder_s21"
 local split=graph.records[cid]
 assert((split~=nil)==(year==134))
 if split then assert(split.parent_species_id=="filter_feeder" and split.year==127)end
 local stamp=E.Save.boundary_stamp(w)
 local function probe(width,focus,expected)
  W=width
  local h=host(w,idx,focus,false);local original=Board.layout;local plan
  Board.layout=function(...)plan=original(...);return plan end
  panel(h,geometry(h));Board.layout=original
  local tag,focus_button,atlas_button
  for _,n in ipairs(h.nodes)do
   if n.text=="ОТДЕЛЕНИЕ · Г. 127" then tag=n end
  end
  for _,b in ipairs(h.buttons)do
   if b.action=="tree_toggle_focus" then assert(not focus_button);focus_button=b.node
   elseif b.action=="tree_show_atlas" then atlas_button=b.node end
  end
  assert((tag~=nil)==expected and not overlap(focus_button,atlas_button))
  assert(plan.points.filter_feeder and (plan.points[cid]~=nil)==(focus and split~=nil))
  if not focus then
   local prior=before(bio,bio.species[idx],false);local ct=0
   for id in pairs(plan.points)do assert(prior[id]);ct=ct+1 end
   assert(ct==14)
  elseif split then
   assert(#plan.edges==1 and plan.edges[1].parent=="filter_feeder" and plan.edges[1].child==cid)
  end
 end
 for _,size in ipairs({960,1200})do
  probe(size,false,split~=nil);probe(size,true,false)
 end
 if split then
  bio.speciation_log[#bio.speciation_log+1]=split
  assert(not Board.graph(bio).records[cid]);probe(960,false,false)
  bio.speciation_log[#bio.speciation_log]=nil
 end
 assert(E.Save.boundary_stamp(w)==stamp)
end
local routes={{3874973,182},{69651375,246},{1466206,149}}
local maxlinks,nevermiss,checked,oldedges,newedges=0,0,0,0,0
local ratios={overview={},focus={}}
for _,r in ipairs(routes)do
 local w=standard(r[1],r[2]);local stamp=E.Save.boundary_stamp(w)
 local bio=w.planet.biosphere;local graph=Board.graph(bio)
 local valid,miss=0,0
 for _,s in ipairs(bio.species)do
  if graph.parents[s.id] then valid=valid+1;assert(graph.records[s.id].parent_species_id==graph.parents[s.id])
  elseif s.parent_species_id then miss=miss+1 end
 end
 assert(miss==0,"ordinary ancestry must all validate")
 print("GRAPH",r[1],w.meta.year,#bio.species,valid)
 local tests={1,math.min(8,#bio.species),#bio.species}
 for i,s in ipairs(bio.species)do if graph.parents[s.id] and graph.parents[graph.parents[s.id]] then tests[#tests+1]=i;break end end
 for _,sel in ipairs(tests)do
  for _,focus in ipairs({false,true})do
   local old=before(bio,bio.species[sel],focus)
   for _,size in ipairs({960,1200})do
    W=size;local self=host(w,sel,focus,false);local g=geometry(self)
    -- Trace actual production layout and glyph/portrait rendering.
    local original=Board.layout;local plan
    Board.layout=function(...)plan=original(...);return plan end
    panel(self,g);Board.layout=original
    assert(plan and plan.points[bio.species[sel].id])
    local hit,ids={},{}
    for _,b in ipairs(self.buttons)do
     local n=tonumber(b.action:match("^tree_species_(%d+)$"))
     if n then
      local s=bio.species[n];assert(s and not ids[s.id] and plan.points[s.id])
      ids[s.id]=true;hit[#hit+1]=b.node
      local p=plan.points[s.id]
      assert(b.node.position.x==p.x and b.node.position.y==p.y)
      assert(p.w>23 and p.h>23,("tiny card %dx%d in %s"):format(p.w,p.h,s.id))
      assert(p.x-p.w*.5>=g.margin and p.x+p.w*.5<g.side_left)
      assert(p.y-p.h*.5>=83 and p.y+p.h*.5<=g.height-98)
     end
    end
    for id in pairs(old)do assert(ids[id],"prior selectable species disappeared "..id);nevermiss=nevermiss+1 end
    for id in pairs(plan.points)do assert(ids[id],"layout point without touch "..id) end
    for i,a in ipairs(hit)do for j=i+1,#hit do assert(not overlap(a,hit[j]),"overlap")end end
    local expected=0
    for id in pairs(ids)do if graph.parents[id] and ids[graph.parents[id]] then expected=expected+1 end end
    assert(#plan.edges==expected,"lost real ancestry")
    for _,e in ipairs(plan.edges)do
      assert(graph.parents[e.child]==e.parent and graph.records[e.child])
      local p,c=plan.points[e.parent],plan.points[e.child]
      if (e.orient or plan.orient)=="up" then assert(c.y-c.h*.5>p.y+p.h*.5)else assert(c.x-c.w*.5>p.x+p.w*.5)end
    end
    -- Old geometry: diameter was limited by mutation step spacing and
    -- ring slot, even for naturally wide creatures. Compare recipe fits,
    -- not GPU pixels or invented artwork.
    local groups,levels={},{}
    for _,species in ipairs(bio.species)do
      if old[species.id]then
       local gen=species.generation or 0
       if not groups[gen]then groups[gen]=0;levels[#levels+1]=gen end
       groups[gen]=groups[gen]+1
      end
    end
    local sparse=focus and #levels<=3
    local step=math.min(sparse and 107 or 88,((540-178)-156-(focus and 30 or 0))/math.max(1,#levels-1))
    local inner=g.side_left-g.margin-28-44-12
    local seen_edges=0
    for _,species in ipairs(bio.species)do if old[species.id]then
      local gen=species.generation or 0
      local spacing=math.min(inner/groups[gen],sparse and 166 or 120)
      local show=(#levels==1 or step>=43) and spacing>=52
      local active=species.id==bio.species[sel].id
      local cap=sparse and (active and 104 or 92) or (active and 76 or 62)
      local limit=#levels==1 and cap or (step-(show and 21 or 7))
      local d=math.max(14,math.min(cap,spacing-12,limit))*(active and 1.12 or .98)
      local _,ratio,_,_,recipe=Fauna.shape(species,w.meta.seed)
      if ratio then
       local point=plan.points[species.id]
       local oldw=math.min(d*.97,d*.92*ratio)
       local art_h=point.h-(point.h>78 and 24 or 16)-3
       local fit=assert(Board.fit_art(ratio,recipe,point.w-7,art_h))
       assert(fit.visible_w<=point.w-7+1e-6 and fit.visible_h<=art_h+1e-6)
       local neww=fit.width
       if neww>0 then local group=ratios[focus and "focus" or "overview"];group[#group+1]=neww/oldw end
      end
      local parent=graph.parents[species.id]
      if parent and old[parent] and gen>(graph.by_id[parent].generation or 0)then seen_edges=seen_edges+1 end
    end end
    oldedges,newedges=oldedges+seen_edges,newedges+expected
    maxlinks=math.max(maxlinks,expected)
    checked=checked+1
    assert(E.Save.boundary_stamp(w)==stamp)
    print("LAYOUT",r[1],w.meta.year,sel,bio.species[sel].id,size,tostring(focus),#hit,expected,plan.orient,plan.standalone,plan.outside)
   end
  end
 end
 -- Verify ordinary habitat controls with the new compact branch header.
 for _,size in ipairs({960,1200})do
   W=size;local self=host(w,1,false,false);self.species_details=false
   local g=geometry(self);panel(self,g)
   local hit,habitat,control={},{},{}
   for _,b in ipairs(self.buttons)do
      if b.action:match("^tree_species_")then hit[#hit+1]=b.node
      elseif b.action:match("^species_habitat_pick_")then habitat[#habitat+1]=b.node
      elseif b.action=="tree_toggle_focus" or b.action=="tree_show_atlas" then control[#control+1]=b.node end
   end
   for _,h in ipairs(habitat)do
      for _,t in ipairs(hit)do assert(not overlap(h,t),"habitat overlaps tree hit")end
      for _,t in ipairs(control)do assert(not overlap(h,t),"habitat overlaps header")end
   end
   for _,h in ipairs(control)do for _,t in ipairs(hit)do assert(not overlap(h,t),"header overlaps tree")end end
   if #control==2 then assert(not overlap(control[1],control[2]),"header overlaps itself")end
   print("HABITAT NAV",r[1],size,#habitat,#hit,#control)
 end
 -- Atlas keeps every founder's original selection action; panel supports both widths.
 for _,size in ipairs({960,1200})do
   W=size;local self=host(w,1,false,true);panel(self,geometry(self))
   local seen={}
   for _,b in ipairs(self.buttons)do
    local n=tonumber(b.action:match("^tree_species_(%d+)$"))
    if n then assert(not seen[n]);seen[n]=true end
   end
   for i,s in ipairs(bio.species)do assert((seen[i]==true)==(not graph.parents[s.id]))end
 end
 local child_id=next(graph.parents)
 if child_id then
   local e=graph.records[child_id]
   local log=bio.speciation_log;log[#log+1]=e
   local denied=Board.graph(bio);assert(not denied.parents[child_id])
   log[#log]=nil
   local orig=e.parent_species_id;e.parent_species_id="unknown"
   denied=Board.graph(bio);assert(not denied.parents[child_id]);e.parent_species_id=orig
 end
 assert(E.Save.boundary_stamp(w)==stamp)
end
assert(maxlinks>=3 and nevermiss>50)
for name,rows in pairs(ratios)do table.sort(rows);print("RECIPE WIDTH RATIO",name,#rows,("median %.2f min %.2f"):format(rows[math.floor(#rows/2)],rows[1]))end
print("EDGE DISPLAY",oldedges,newedges)
print("PASS",checked,"layouts",nevermiss,"old hit targets retained",maxlinks,"max verified links; actual native preview not run")
