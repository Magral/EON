-- Two actual pairs in the same living ordinary house, same pigment and orientation.
-- This verifies the unchanged identity recipe and real GUI uniforms, not GPU pixels.
local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local P=require'hybrid.figure_portrait';local End=require'scripts.figure_observation_end'
local function yes()return true end
local function vec(x,y,z,w)return{x=x or 0,y=y or 0,z=z or 0,w=w or 0}end
vmath={vector3=vec,vector4=vec}
local function dup(v)if type(v)~='table'then return v end;local o={};for k,x in pairs(v)do o[k]=dup(x)end;return o end
local function eq(a,b)if type(a)~=type(b) then return false elseif type(a)~='table'then return a==b end
 for k,v in pairs(a)do if not eq(v,b[k])then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local files={};sys={save=function(k,x)files[k]=dup(x);return true end,load=function(k)return dup(files[k])end}
local allocated={}
gui={new_box_node=function(pt,size)local n={pt=pt,size=size,kids={}};allocated[n]=true;return n end,
 set_size=function(n,s)n.size=s end,get_screen_position=function(n)return n.pt end,set_position=function(n,p)n.pt=p end,
 set_texture=function(n,t)n.tex=t end,play_flipbook=function(n,k)n.file=k end,set=function(n,k,v)n[k]=v end,
 set_scale=function(n,v)n.flip=v.x end,set_clipping_mode=function(n)n.mask=true end,
 set_parent=function(ch,root)ch.parent=root;root.kids[#root.kids+1]=ch end}
for _,k in ipairs{'set_color','set_size_mode','set_material','set_clipping_visible'}do gui[k]=function()end end
gui.delete_node=function(n)assert(allocated[n]);allocated[n]=nil;for _,c in ipairs(n.kids)do if allocated[c]then gui.delete_node(c)end end end
local w=assert(W.new_standard(3874973,true,true))
while w.meta.year<180 do
 if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w)end
 local t=assert(T.start(w)); if t.phase=='choice' and t.choice_kind=='community' then
  w=assert(T.resolve_community(w,t.choice_id,'delegate',yes)) else w=assert(T.advance_detached(w,yes)) end
end
local expected={[1628722295]='Тарет',[714938123]='Вейун',[2049504931]='Вейен',[1135720759]='Севис'}
local function check(w)
 local l=w.civilization.figures.lines[1];assert(l.portrait_base.body=='filter_a_risen')
 local stamp=E.Save.boundary_stamp(w); local sampled={}
 for _,p in ipairs(l.people)do
  local key=p.portrait and p.portrait.k
  if expected[key]then
   assert(p.name==expected[key] and p.adult_year<=180 and End.before(p,180) and (not p.death_year or p.death_year>180))
   local f=assert(P.describe(l,p));assert(f.file=='filter_a_risen')
   sampled[key]=f
   for _,fit in ipairs{{w=200,h=120},{w=52,h=52,swimmer_thumb=true}}do
    local n,seen=P.draw(l,p,0,0,fit.w==52 and 54 or 190,nil,fit,180)
    assert(eq(f,seen))
    local plate=n.mask and n.kids[1] or n
    assert(plate.file==f.file and plate.tex=='figure_filter_risen')
    assert(plate.figure_mark.x==f.mark_x and plate.figure_mark.y==f.mark_y and plate.figure_mark.z==.12
        and plate.figure_mark.w==f.flip and plate.family_ink.w==f.variation)
    assert(eq({plate.figure_ink.x,plate.figure_ink.y,plate.figure_ink.z},f.ink))
    gui.delete_node(n);assert(not next(allocated))
   end
  end
 end
 for _,pair in ipairs{{1628722295,714938123},{1135720759,2049504931}}do
  local a,b=assert(sampled[pair[1]]),assert(sampled[pair[2]])
  assert(eq(a.ink,b.ink) and eq(a.family,b.family) and a.flip==b.flip and a.mark_x<.22 and b.mark_x>.50)
  print("SHIELD",w.meta.seed,l.name,expected[pair[1]],pair[1],a.mark_x,expected[pair[2]],pair[2],b.mark_x,a.flip)
 end
 -- Other actual named bodies retain their existing non-risen modes.
 for _,line in ipairs(w.civilization.figures.lines)do
  local member=line.people[1];local f=P.describe(line,member)
  if f and f.body and f.body~='filter_a_risen' then
   local n=P.draw(line,member,0,0,190,nil,{w=200,h=120},180)
   assert(n.figure_mark and n.figure_mark.z~=.12)
   gui.delete_node(n);assert(not next(allocated))
  end
 end
 assert(E.Save.boundary_stamp(w)==stamp)
 return sampled
end
local before=check(w);assert(E.Save.save(w,'shield'));local restored=assert(E.Save.load('shield'))
assert(eq(before,check(restored)) and E.Save.boundary_stamp(w)==E.Save.boundary_stamp(restored))
print("RISEN PERSONAL SHIELD PASS")
