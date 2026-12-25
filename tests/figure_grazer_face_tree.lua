-- Real ordinary worlds, production tree and portrait renderer. GUI and sys
-- transport are mocks: this records layout/texture commands, not frames.
local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local Tree=require'scripts.figure_family_tree';local P=require'hybrid.figure_portrait';local S=require'scripts.figure_epoch_style'
local function yes() return true end
local function vec(x,y,z,w)return{x=x or 0,y=y or 0,z=z or 0,w=w or 0}end
vmath={vector3=vec,vector4=vec}
local function dup(v)if type(v)~='table'then return v end;local o={};for k,x in pairs(v)do o[k]=dup(x)end;return o end
local state;sys={save=function(_,x)state=dup(x);return true end,load=function()return dup(state)end}
local allocated={}
gui={new_box_node=function(pt,size)local n={pt=pt,size=size,kids={}};allocated[n]=true;return n end,
 set_size=function(n,s)n.size=s end,get_screen_position=function(n)return n.pt end,set_position=function(n,p)n.pt=p end,
 set_texture=function(n,t)n.tex=t end,play_flipbook=function(n,k)n.file=k end,set=function(n,k,v)n[k]=v end,
 set_scale=function(n,v)n.flip=v.x end,set_clipping_mode=function(n)n.mask=true end,
 set_parent=function(ch,root)ch.parent=root;root.kids[#root.kids+1]=ch end}
for _,k in ipairs{'set_color','set_size_mode','set_material','set_clipping_visible'}do gui[k]=function()end end
gui.delete_node=function(n)assert(allocated[n]);allocated[n]=nil;for _,c in ipairs(n.kids)do if allocated[c]then gui.delete_node(c)end end end
local function through(seed,year)
 local w=assert(W.new_standard(seed,true,true))
 while w.meta.year<year do
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w)end
  local t=assert(T.start(w)); if t.phase=='choice' and t.choice_kind=='community' then
   w=assert(T.resolve_community(w,t.choice_id,'delegate',yes)) else w=assert(T.advance_detached(w,yes)) end
 end;return w
end
-- Specific landmarks measured on the original plates: eye, beak tip, crest,
-- and lower jaw. A crop can omit the working body but never these features.
local landmarks={
 grazer_upright={{340/620,58/840},{402/620,86/840},{326/620,12/840},{380/620,100/840}},
 grazer_hump={{535/704,154/880},{631/704,218/880},{520/704,70/880},{602/704,235/880}},
}
local function check(w,body)
 local l=w.civilization.figures.lines[1];assert(l.portrait_base.body==body);local stamp=E.Save.boundary_stamp(w)
 local view=assert(Tree.page({line=l,focus=1},w.meta.year));local count=0;local spans={}
 for _,width in ipairs{960,1200}do
  local ui={colors={},text=function()end,button=function()end,box=function()end}
  ui.portrait=function(line,p,x,y,d,era,fit,year)
   local f=assert(P.describe(line,p));assert(f.body==body)
   if d>75 and not fit.tree_large then
    assert(not fit.grazer_thumb and fit.citizen and era and P.civic_image(line,p,era))
    local n=P.draw(line,p,x,y,d,era,fit,year)
    assert(not n.mask and n.file==body and #n.kids==1 and n.kids[1].file==P.civic_image(line,p,era))
    return n
   end
   assert(fit.grazer_thumb and not fit.citizen and fit.w<=(fit.tree_large and 92 or 54))
   local n=P.draw(line,p,x,y,d,era,fit,year)
   assert(n.mask and #n.kids==1 and n.kids[1].file==body,'outer stencil or identity lost')
   local face=n.kids[1];assert(face.figure_ink.w==f.pose and face.family_ink.w==f.variation and face.flip==f.flip)
   local pp={};for _,pt in ipairs(landmarks[body])do
    local xx=face.pt.x+(pt[1]-.5)*face.size.x*face.flip
    local yy=face.pt.y+(.5-pt[2])*face.size.y
    assert(math.abs(xx-n.pt.x)<=n.size.x/2 and math.abs(yy-n.pt.y)<=n.size.y/2,'face clipped')
    pp[#pp+1]=xx
   end
   local span=math.abs(pp[1]-pp[2]);local prior=math.abs(landmarks[body][1][1]-landmarks[body][2][1])*math.min(fit.w,fit.h*f.ratio)
   assert(span>prior*2 and span>=8)
   spans[#spans+1]=span/prior
   count=count+1
   return n
  end
  local s={world=w,nodes={},buttons={}}
  Tree.draw(s,{width=width,height=540,margin=15},{line=l},view,ui)
  for _,node in ipairs(s.nodes)do gui.delete_node(node)end
  assert(not next(allocated),'leaked a masked root or child')
 end
 assert(count>=2 and E.Save.boundary_stamp(w)==stamp)
 table.sort(spans)
 local founder=l.people[1]
 print("GRAZER IDENTITY",w.meta.seed,body,founder.name,founder.portrait.k,count,string.format("eye-to-muzzle x%.2f",spans[1]),stamp)
end
for _,c in ipairs{{104729,118,'grazer_upright'},{128,160,'grazer_hump'}}do
 local w=through(c[1],c[2]);check(w,c[3]);assert(E.Save.save(w,'grazer-face'));local restored=assert(E.Save.load('grazer-face'));check(restored,c[3])
end
for _,id in ipairs{'grazer_a','grazer_b','filter_a_risen','plant_mobile_frond'}do
 assert(not P.grazer_stamp({file=id,body=id},{grazer_thumb=true,w=52,h=52}))
end
assert(not P.grazer_stamp({file='grazer_upright',body='grazer_upright'},{grazer_thumb=true,w=52,h=52,citizen=true}))
assert(not P.grazer_stamp({file='grazer_upright',body='grazer_upright'},{grazer_thumb=true,w=100,h=100}))
print("GRAZER FACE TREE PASS")
