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
 set_pivot=setter("pivot"),play_flipbook=setter("image"),set_parent=setter("parent"),set_rotation=setter("rotation"),set=setter("shader")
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
local panel=assert(lookup(env.init,"draw_outcome"))
local geometry=assert(lookup(env.init,"get_geometry"))
local Timeline=require "scripts.outcome_timeline_art"
local Family=require "scripts.outcome_family_span"
local Proof=require "tests.proof.outcome_first"
local View=require "scripts.outcome_view"
local function host(w,details,live)
 return {world=w,view="outcome",world_index=1,outcome_achievements=details,outcome_live=live,
  nodes={},buttons={},dynamic_textures={},pixel_cache=Cache.new(96,4*1024*1024),paused=true}
end
local function captions(self,s)
 local found={}
 for _,v in ipairs(self.nodes)do if v.text==s then found[#found+1]=v end end
 return found
end
local function actions(self,action)
 local found={}
 for _,b in ipairs(self.buttons)do if b.action==action then found[#found+1]=b.node end end
 return found
end
local function check_read(w,seed,observing)
 local info=E.Planetary.summary(w)
 local view=View.present(info,false)
 local stamp=E.Save.boundary_stamp(w)
 local full=Timeline.full_list(view.achievements)
 local last=0;local missing=false
 for _,m in ipairs(full)do
  if m.year then assert(not missing and m.year>=last);last=m.year
  else missing=true end
 end
 local shown=Timeline.highlight(view.milestones)
 assert(shown[1].id=="life" and shown[1].year==1 and shown[2].id=="sapience")
 local original=assert(Timeline.read(w,shown[1]));assert(original.kind=="initial")
 assert(original.forms[1].id=="cyanobacteria" and original.forms[1].lineage_id=="cyanobacteria")
 assert(original.forms[2].id=="filter_feeder" or original.forms[2].role~="producer")
 local portrait=Timeline.read(w,shown[2])
 if seed==20841071 then
  assert(#shown==4 and shown[3].id=="clean" and shown[3].year==243 and shown[4].id=="balance" and shown[4].year==618)
  local f=assert(Family.read(w))
  assert(f.line.name=="Мейэ" and f.edges==19 and f.span==521)
  assert(f.first.name=="Саиор" and f.first_year==97 and f.last.name=="Ориис" and f.last_year==618)
  assert(f.middle.name=="Нарор" and f.child.name=="Севан" and f.middle_year==356)
  -- A same-house member cannot substitute for a broken link. This old
  -- grandparent is neither a visible panel nor the already checked endpoint.
  local p=f.line.people[32]
  local saved=p.parent_id;p.parent_id=p.id;assert(not Family.read(w));p.parent_id=saved
  local biological=p.relation;p.relation="apprentice";assert(not Family.read(w));p.relation=biological
  local real=p.birth_year;p.birth_year=real+1;assert(not Family.read(w));p.birth_year=real
  local previous=p.id;p.id=f.line.people[17].id;assert(not Family.read(w));p.id=previous
  print("FAMILY SPAN",f.line.name,f.edges,f.span,f.first.name,f.middle.name,f.child.name,f.middle_year,f.last.name)
  local clean=assert(Timeline.read(w,shown[3]));assert(clean.kind=="clean_award")
  local balance=Timeline.read(w,shown[4]);assert(balance and balance.kind=="balance_person", "No proven contemporary")
  print("BALANCE PROOF",balance.era.id,balance.fact.record.id,balance.fact.person.id,balance.fact.person.name,balance.fact.person.portrait.k,balance.fact.art)
  assert(balance.fact.person.adult_year<618 and balance.fact.record.year==balance.fact.person.birth_year)
  local prior=balance.fact.record.parent_id;balance.fact.record.parent_id="missing";local other=Timeline.read(w,shown[4]);assert(not other or other.fact.person~=balance.fact.person);balance.fact.record.parent_id=prior
  local era_id=balance.era.id;balance.era.id=0;assert(not Timeline.read(w,shown[4]));balance.era.id=era_id
  local ring=w.civilization.figures.events;local damaged={} for _,r in ipairs(ring)do if r.kind~="birth" then damaged[#damaged+1]=r end end
  w.civilization.figures.events=damaged;assert(not Timeline.read(w,shown[4]));w.civilization.figures.events=ring
  local checks=w.planetary.outcome.stats.best.checks;local ident=checks[2].id;checks[2].id=checks[1].id
  assert(not Timeline.read(w,shown[4]));checks[2].id=ident
  assert(portrait and portrait.kind=="person" and portrait.fact.basis=="durable_origin")
  assert(portrait.fact.person.id=="lineage.civilization_1.1" and portrait.fact.person.name=="Саиор"
     and portrait.fact.person.first_seen==97 and portrait.fact.kin==1)
  local line,p=portrait.fact.line,portrait.fact.person
  local year=line.founding.year;line.founding.year=year+1
  assert(not Timeline.read(w,shown[2]));line.founding.year=year
  local events=w.civilization.figures.events;local id=events[2].id;events[2].id=events[1].id
  assert(not Timeline.read(w,shown[2]));events[2].id=id
  assert(not Timeline.read(w,{id="sapience",year=98}))
 else assert(#shown==2 and shown[2].year==93 and not Family.read(w)) end
 for _,width in ipairs({960,1200})do
  W=width
  for _,detail in ipairs({false,true})do
   local self=host(w,detail,false);local g=geometry(self)
   local seen={}
   local prior=Timeline.draw
   Timeline.draw=function(s,m,x,y,ww,hh,ui)
      seen[#seen+1]={m=m,x=x,y=y,w=ww,h=hh}
      return prior(s,m,x,y,ww,hh,ui)
   end
   panel(self,g);Timeline.draw=prior
   assert(#captions(self,view.title)==1)
   assert(#actions(self,"outcome_achievements")==1 and #actions(self,"outcome_live")==1)
   assert(#actions(self,"outcome_continue")== (observing and 0 or 1))
   assert(self.archive_portrait_targets[0].seed==seed and self.archive_portrait_targets[0].year==math.floor(w.meta.year/8))
   assert(#captions(self,"ПЛАНЕТА СЕЙЧАС  ·  ГОД "..w.meta.year)==1)
   if not detail then
    assert(#seen==#shown)
    assert(self.archive_portrait_targets[0].node.size.x>=278)
    for i,card in ipairs(seen)do
     assert(card.m.id==shown[i].id and card.m.year==shown[i].year and card.h==124)
     assert(card.x-card.w/2>=g.margin and card.x+card.w/2<width-g.margin)
     if i>1 then assert(card.x-card.w/2>seen[i-1].x+seen[i-1].w/2)end
     assert(#captions(self,"ГОД "..card.m.year)==1)
    end
    assert(#captions(self,"ИСХОДНЫЕ ФОРМЫ · РЕК.")==1)
    if portrait then assert(#captions(self,"РЕКОНСТРУКЦИЯ · РОД")==1)end
   else
    assert(#seen==0)
    if seed==20841071 then
     for _,name in ipairs({"Саиор","Нарор","Ориис","Ребёнок: Севан","РОД «Мейэ»  ·  521 Г. МЕЖДУ ЗАПИСЯМИ",
       "Связей родитель → ребёнок: 19. Родство не означает вклад в зрелость. Портреты — реконструкции."})do
      local a=captions(self,name);assert(#a==1,name)
      local extent=metrics(nil,name).width*(a[1].scale and a[1].scale.x or .55)
      if name:find("Связей") then assert(extent<(width-2*g.margin)*.757-10)end
     end
     assert(#captions(self,"ВЕХИ ПЛАНЕТЫ")==0)
    else assert(#captions(self,"ВЕХИ ПЛАНЕТЫ")==1)end
    local prior_y=math.huge
    for _,m in ipairs(full)do
     local label=(m.year and m.year.." · " or "— · ")..m.name
     local n=assert(captions(self,label)[1],label)
     assert(n.position.y<prior_y);prior_y=n.position.y
    end
   end
   assert(E.Save.boundary_stamp(w)==stamp)
   print("OUTCOME LAYOUT",seed,w.meta.year,width,detail,observing,#view.milestones,#seen,portrait and portrait.fact.basis or "symbol")
  end
  if observing then
    local self=host(w,false,true);panel(self,geometry(self))
    assert(#captions(self,"ПЛАНЕТАРНЫЙ ИТОГ · СЕЙЧАС")==1)
    assert(#captions(self,"ПЛАНЕТА СЕЙЧАС  ·  ГОД "..w.meta.year)==1)
    assert(#actions(self,"outcome_continue")==0 and #actions(self,"outcome_live")==1)
    assert(E.Save.boundary_stamp(w)==stamp)
  end
 end
end
for _,seed in ipairs({4817534,20841071}) do
 local w=Proof.play(seed,false)
 check_read(w,seed,false)
 w=Proof.continue(w,seed)
 check_read(w,seed,true)
end
print("PASS: natural first outcomes, full chronologies and observed-current separation, 960/1200 layout; no native capture")
