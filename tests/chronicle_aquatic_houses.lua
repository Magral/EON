-- Two actual ordinary founding/expansion histories. These are first recorded
-- members of different local houses, never named migration participants.
local E=require'scripts.eon';local W=require'scripts.world_slots';local V=require'scripts.chronicle_view'
local F=require'scripts.figures_reader';local A=require'scripts.chronicle_aquatic_houses'
local Current=require'scripts.chronicle_situation_view';local Portrait=require'hybrid.figure_portrait'
local _,view,_,after=require('tests.chronicle_literary_view_probe')(E,V,F,'art',true)
local function copy(t)if type(t)~="table"then return t end;local o={}for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function kept(w,id)for _,e in ipairs(w.chronicle.entries)do if e.id==id then return e end end end
local function para(t)local a={}for i,z in ipairs(t)do a[i]=z.text end return table.concat(a,"|")end
local colors={panel={.06,.09,.13,1},panel_alt={.08,.12,.17,1},accent={.30,.75,.70,1},muted={.52,.68,.72,1},text={.80,.87,.88,1},selected={.96,.71,.37,1},border={.14,.28,.31,1},background={.023,.055,.083,1}}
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
local real=A.draw
local function record(w,e,ww,hh,which)
 nodes,portraits={},{}
 local u={box=box,text=text,colors=colors}
 u.origin_portrait=function(l,p,x,y,d,era,fit,year)
  assert(not era and p.first_seen==year and p.adult_year==year)
  local n=assert(Portrait.draw(l,p,x,y,d,nil,fit,year))
  assert(n.size.x<=fit.w+1 and n.size.y<=fit.h+1)
  portraits[#portraits+1]={person=p.id,year=year,image=n.image,key=p.portrait.k};return n
 end
 u.colony_portrait=function(z,source,l,p,index,x,y,d,fit,era)
  assert(z==w and not era and index==1 and p.first_seen==e.year and p.adult_year==e.year)
  local n=assert(Portrait.draw_colony(z,source,l,p,index,x,y,d,fit,nil))
  assert(n.size.x<=fit.w+1 and n.size.y<=fit.h+1)
  portraits[#portraits+1]={person=p.id,year=e.year,image=n.image,key=p.portrait.k};return n
 end
 A.draw=which=="new" and real or function()return false end
 Current.draw({world=w,nodes={}},ww*.5,hh*.5,ww,hh,assert(Current.read(e,w)),u)
 A.draw=real
 assert(#portraits==(which=="new" and 2 or 0))
 if which=="new" then
  local d=assert(A.read(w,e));assert(portraits[1].key==d.person.portrait.k and portraits[2].key==d.local_person.portrait.k)
  assert(portraits[1].year==d.from_year and portraits[2].year==d.to_year)
  local food=false
  for _,n in ipairs(nodes)do if n.text then
    if n.text==Current.read(e,w).place then food=true end
    local len=0 for _ in n.text:gmatch("[^\128-\191]")do len=len+1 end
    local est=len*10.84375*n.scale*1.3
    assert(n.pos.x-est*.5>=-1 and n.pos.x+est*.5<=ww+1,("caption overflow: %s %s %.1f"):format(e.id,n.text,est))
  end end
  assert(food)
 end
 for _,n in ipairs(nodes)do
  local x,y=n.pos.x,n.pos.y
  if n.material=="chronicle_plate" then print("PLATE",x,y,n.size.x,n.size.y,vec(n.plate_view),vec(n.plate_land))
  elseif n.material=="story_ocean_floor" then print("OCEAN",x,y,n.size.x,n.size.y,vec(n.floor_parameters),vec(n.floor_shape),vec(n.surface_optics))
  elseif n.text then print("TEXT",x,y,n.text,n.scale,color(n))
  elseif n.image then print("SPRITE",x,y,n.size.x,n.size.y,n.texture,n.image,color(n),n.scale and n.scale.x or 1,"center")
  else print("BOX",x,y,n.size.x,n.size.y,color(n))end
 end
end
local function guards(w,e)
 local o=assert(Current.read(e,w))
 local sentinel={};local state={world=w,nodes={sentinel}}
 local created,deleted={},{}
 local function node(s)
  local n={};s.nodes[#s.nodes+1]=n;created[n]=true;return n
 end
 local vg,gg=vmath,gui
 vmath={vector4=v,vector3=v};gui={set_material=function()end,set=function()end,
  delete_node=function(n)assert(created[n] and not deleted[n]);deleted[n]=true end}
 local u={box=node,text=node,colors=colors}
 for _,size in ipairs{{179,152},{208,119},{420,180},{309,287},{420,277}}do
  assert(not A.draw(state,0,0,size[1],size[2],o,u) and #state.nodes==1 and not next(created))
 end
 assert(not A.read({},e))
 local rules=require "scripts.situation_rule_catalog"
 local original=rules.observation
 local q=original(e)
 for _,broken in ipairs{{rule_id=q.rule_id,society_id=q.society_id,actors=q.actors},
   {rule_id=q.rule_id,society_id=q.society_id,site=q.site},
   {rule_id=q.rule_id,society_id=q.society_id,site=q.site,actors={q.actors[1]}}}do
  rules.observation=function()return broken end;assert(not A.read(w,e))
 end
 rules.observation=original
 local fp=F.founding_portrait;F.founding_portrait=function(...)local l,p=fp(...);return l,p,"no_atlas" end
 assert(not A.read(w,e));F.founding_portrait=fp
 for _,size in ipairs{{208,152},{397,287}}do
  for _,fail in ipairs{1,2}do
   created,deleted={},{}
   local function port(i)
    if fail==i then return nil end
    local n={};created[n]=true;return n
   end
   u.origin_portrait=function()return port(1)end;u.colony_portrait=function()return port(2)end
   assert(not A.draw(state,0,0,size[1],size[2],o,u) and #state.nodes==1 and state.nodes[1]==sentinel)
   assert(next(created));for n in pairs(created)do assert(deleted[n])end
  end
 end
 vmath,gui=vg,gg
end
local actual=Current.draw
for _,t in ipairs{{3874973,182,143,118,88,97,81,545948573,487659331,"filter_a_risen"},
                  {1466206,180,137,93,81,75,76,1677321956,51975864,"filter_b_swimming"}}do
 local w=assert(W.new_standard(t[1],true,true));local r=E.RNG.for_biosphere(w);while w.meta.year<t[2]do E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state()
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w)end
 end
 local e=assert(kept(w,t[3]));local d=assert(A.read(w,e))
 assert(d.first.id==t[4] and d.from_year==t[5] and d.from==t[6] and d.to==t[7]
  and d.person.portrait.k==t[8] and d.local_person.portrait.k==t[9] and d.body==t[10])
 assert(d.proof.after.founded.population==26 and d.local_person.first_seen==e.year)
 local stamp=assert(E.Save.boundary_stamp(w))
 guards(w,e)
 local broken=copy(w);kept(broken,e.id).situation=nil;assert(not A.read(broken,kept(broken,e.id)))
 broken=copy(w);kept(broken,t[4]).society_origin=nil;assert(not A.read(broken,kept(broken,e.id)))
 broken=copy(w);for _,l in ipairs(require("scripts.colony_house_reader").lines(broken))do if l.id==d.local_line.id then l.colony.observer.person_id="unrelated" end end
 assert(not A.read(broken,kept(broken,e.id)))
 local changed=copy(w);changed.planet.map.regions[t[6]].biome="desert";changed.planet.map.regions[t[7]].biome="desert"
 local proof=assert(A.read(changed,kept(changed,e.id)));assert(proof.person.portrait.k==t[8] and proof.local_person.portrait.k==t[9])
 assert(not A.read(w,d.first))
 for _,width in ipairs{960,1200}do
  -- Same actual detail renderer and action buttons, with its one changed
  -- art hook enabled/disabled. The model prose always comes from native facts.
  Current.draw=function(s,x,y,w,h,o,u)
   u.habitat=function()return true end
   u.origin_portrait=function(l,p,_,_,_,_,_,year)assert(l==d.line and p==d.person and year==d.from_year);return {}end
   u.colony_portrait=function(z,l,ll,p,i)assert(z==s.world and l==d.line and ll==d.local_line and p==d.local_person and i==1);return {}end
   return actual(s,x,y,w,h,o,u)
  end
  A.draw=function()return false end;local a,b,m=view(w,e,width,after)
  A.draw=real;local j,c,n=view(w,e,width,after);Current.draw=actual
  assert(para(a)==para(j) and b==c and m~=n)
  for i,q in ipairs(j)do assert(q.x==a[i].x and q.y==a[i].y and q.w==a[i].w and q.scale==a[i].scale)end
  assert(n:find("РЕКОНСТРУКЦИЯ ОБЛИКА · НЕ СЦЕНА ПЕРЕСЕЛЕНИЯ",1,true))
  assert(n:find(d.person.name,1,true) and n:find(d.local_person.name,1,true))
  local vg,gg=vmath,gui;vmath={vector4=v,vector3=v};gui=mock
  for _,compact in ipairs{false,true}do
   local ww=compact and (width-2*math.max(14,.018*width)-42)/4-12 or math.min(width-2*math.max(14,.018*width),1060)*.43
   local hh=compact and 323*.47 or 287
   for _,which in ipairs{"old","new"}do
    print("SCENE",table.concat({t[1],e.id,width,tostring(compact),which},"/"),math.floor(ww+.5),math.floor(hh+.5),stamp)
    record(w,e,ww,hh,which);print("END")
   end
  end
  vmath,gui=vg,gg
 end
 assert(stamp==E.Save.boundary_stamp(w));print("PASS",t[1],e.id,stamp);io.flush()
end
