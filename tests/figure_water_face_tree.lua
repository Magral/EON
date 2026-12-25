local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local H=require'scripts.colony_house_reader';local A=require'hybrid.figure_portrait';local K=require'scripts.figure_kin_story'
local Tree=require'scripts.figure_family_tree';local F=require'scripts.figures'
local function yes() return true end
local function dup(x)if type(x)~='table' then return x end;local o={};for k,v in pairs(x)do o[k]=dup(v) end;return o end
local function same(a,b) if type(a)~=type(b) then return false elseif type(a)~='table' then return a==b end
 for k,v in pairs(a)do if not same(v,b[k]) then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local buf={}
sys={save=function(k,v) buf[k]=dup(v);return true end,load=function(k)return dup(buf[k]) end}
-- Capture actual selected shader/plate and member-specific parameters without
-- a renderer. These commands do not produce game frames.
local function vector(x,y,z,w)return{x=x or 0,y=y or 0,z=z or 0,w=w or 0}end
vmath={vector3=vector,vector4=vector};local paints={}
gui={new_box_node=function(pt,size)return{pt=pt,size=size} end,get_screen_position=function(n)return n.pt end,
 set_position=function(n,p)n.pt=p end,set_texture=function(n,t)n.tex=t end,
 play_flipbook=function(n,k)n.file=k;paints[#paints+1]=n end,set=function(n,k,v)n[k]=v end}
for _,k in ipairs({'set_color','set_scale','set_size_mode','set_size','set_material','set_clipping_mode','set_clipping_visible','set_parent'})do gui[k]=function()end end
local function step(w)
 local r=assert(T.start(w));while r.phase=='seeking' do w,r=T.advance_detached(w,yes);assert(w,r) end
 if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
 elseif r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',yes)) end
 return w
end
-- Real atlas requests and GUI ownership; this is NOT a native screenshot.
local allocated={}
gui.new_box_node=function(pt,size) local n={pt=pt,size=size,kids={}};allocated[n]=true;return n end
gui.set_size=function(n,s)n.size=s end
gui.set_scale=function(n,v)n.flip=v.x end
gui.set_parent=function(ch,root) ch.parent=root;if root then root.kids[#root.kids+1]=ch end end
gui.set_clipping_mode=function(n)n.mask=true end
gui.delete_node=function(n)
 assert(allocated[n]);allocated[n]=nil
 for _,c in ipairs(n.kids)do if allocated[c] then gui.delete_node(c) end end
end
local profiles={
 filter_a_risen={{.696,.201},{.792,.172},{.835,.225},{.751,.346}},
 filter_branch_upright={{.678,.197},{.810,.196},{.806,.249},{.716,.328}},
}
local function tree(w,l,o)
 local observed,count={},0
 local staged=os.getenv('EON_STAGED_FACE')=='1' and w.meta.seed==3874973 and o and l.colony.region_id==81
 local seen={};if staged then _G.eon_proof_colony={portraits={}} end
 for _,width in ipairs({960,1200}) do
  local pg=assert(Tree.page({line=l,focus=staged and 2 or 1},w.meta.year))
  local sh={world=w,nodes={},buttons={}};local ui={colors={},text=function()end,button=function()end,box=function()end}
  if o then ui.local_look=function(p,i)
   local f=A.colony_likeness(w,o,l,p,i);return f and {body=f.body,eligible=true}
  end end
  ui.portrait=function(line,p,x,y,d,era,fit,year)
   assert(line==l)
   local i=tonumber(p.id:match("%.(%d+)$"))
   local f=o and A.colony_likeness(w,o,l,p,i) or A.describe(l,p)
   if not f then return end
   if d>75 and not fit.tree_large then assert(not fit.swimmer_thumb);return end
   if not fit.swimmer_thumb then assert(not profiles[f.body] or fit.citizen or p.adult_year>(year or w.meta.year));return end
   assert(not fit.citizen and profiles[f.body]);assert(fit.w<=(fit.tree_large and 92 or 54))
   local clip=o and A.draw_colony(w,o,l,p,i,x,y,d,fit) or A.draw(l,p,x,y,d,era,fit,year)
   assert(clip.mask and #clip.kids==1 and clip.kids[1].file==f.body,'scene must retain outer stencil')
   local face=clip.kids[1];assert(face.figure_ink.w==f.pose and face.family_ink.w==f.variation)
   if staged then
    local actual
    for _,record in ipairs(_G.eon_proof_colony.portraits) do
     if record.node==face and record.who==p.id and record.line==l and record.key==p.portrait.k then actual=record end
    end
    assert(actual and actual.node==clip.kids[1] and actual.node~=clip and face.tex=='figure_filter_risen'
      and face.file=='filter_a_risen','proof hook lost the visible textured child')
    seen[p.id]=actual.key
   end
   local pts=profiles[f.body];local pp={}
   for _,pt in ipairs(pts) do
    local px=face.pt.x+(pt[1]-.5)*face.size.x*face.flip
    local py=face.pt.y+(.5-pt[2])*face.size.y
    assert(math.abs(px-clip.pt.x)<=clip.size.x/2 and math.abs(py-clip.pt.y)<=clip.size.y/2,'eye or jaw clipped')
    pp[#pp+1]=px
   end
   local span=math.abs(pp[1]-pp[2]);local prior=math.abs(pts[1][1]-pts[2][1])*math.min(fit.w,fit.h*f.ratio)
   assert(span>prior*2 and span>=8)
   local key=(o and 'local' or 'origin')..':'..l.id..':'..f.body
   if not observed[key] then print('FACE',w.meta.seed,w.meta.year,l.name,p.name,p.portrait.k,f.body,key,width,d,prior,span) end
   observed[key]=true;count=count+1
   -- UI removes exactly the node retained in its drawn-node list.
   return clip
  end
  Tree.draw(sh,{width=width,height=540,margin=15},{line=l},pg,ui)
  for _,node in ipairs(sh.nodes)do gui.delete_node(node) end
  assert(not next(allocated),'empty masks left after roster cleanup')
 end
 if staged then
  assert(seen[l.id..'.1']==487659331 and seen[l.id..'.2']==1779054217)
  print('STAGED SOURCE PASS',l.id,seen[l.id..'.1'],seen[l.id..'.2'],'visible children of retained masks')
  _G.eon_proof_colony=nil
 end
 return count,observed
end
local total=0;local bodies={};local locals=0
for _,case in ipairs({{69651375,185},{69651375,222},{3874973,88},{3874973,182}}) do
 local w=assert(W.new_standard(case[1],true,true));while w.meta.year<case[2] do w=step(w) end
 local stamp=E.Save.boundary_stamp(w)
 for _,line in ipairs(w.civilization.figures.lines) do
  local body=A.reconstructed_body(line,line.people[1])
  if profiles[body] then local n=tree(w,line);if n>0 then bodies[body]=true;total=total+n end
   for _,l in ipairs(w.civilization.figures.colonies and w.civilization.figures.colonies.lines or {}) do
    if l.society_id==line.society_id and #l.people>=3 then locals=locals+tree(w,l,line) end
   end
  end
 end;assert(E.Save.boundary_stamp(w)==stamp)
end
assert(total>=4 and locals>=2 and bodies.filter_a_risen and bodies.filter_branch_upright)
-- This pre-existing swimmer already had a face crop before these two forms.
-- A neutral clipped portrait must hand its owner the outer node. Removing a
-- child texture alone leaves the stencil alive on the next visit.
local w=assert(W.new_standard(1466206,true,true));while w.meta.year<142 do w=step(w) end
local line=w.civilization.figures.lines[1];local p=line.people[1]
assert(A.reconstructed_body(line,p)=='filter_b_swimming')
local f={swimmer_thumb=true,w=52,h=52}
for _=1,8 do
 local n=A.draw(line,p,100,100,54,nil,f)
 assert(n.mask and n.kids[1].file=='filter_b_swimming')
 gui.delete_node(n);assert(not next(allocated))
end
for _,unknown in ipairs({'filter_a','filter_b','plant','burrow'}) do assert(not A.swimmer_stamp({body=unknown,file=unknown},f)) end
assert(not A.swimmer_stamp({body='filter_a_risen',file='filter_a'},f))
assert(not A.swimmer_stamp({body='filter_branch_upright',file='filter_branch_upright'},{swimmer_thumb=true,w=120,h=54}))
print('WATER FACE TREE PASS',total,locals)
