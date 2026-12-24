-- Two unrelated societies from ordinary player turns. The stone outfit
-- reconstructs the recorded technology, not a profession or personal event.
local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local P=require'hybrid.figure_portrait';local S=require'scripts.figure_epoch_style'
local function yes()return true end
local function vec(x,y,z,w)return{x=x,y=y,z=z,w=w}end
vmath={vector3=vec,vector4=vec};local sprites
gui={new_box_node=function(pt,size)return{pt=pt,size=size} end,set_texture=function(n,t)n.tex=t end,
 play_flipbook=function(n,k)n.file=k;sprites[k]=n end,set=function(n,k,v)n[k]=v end}
gui.get_screen_position=function(n)return n.pt end;gui.set_position=function(n,p)n.pt=p end
gui.set_size=function(n,v)n.size=v end
for _,k in ipairs{'set_color','set_scale','set_size_mode','set_material','set_clipping_mode','set_clipping_visible','set_parent'}do gui[k]=function()end end
local function copy(t)if type(t)~='table'then return t end;local o={};for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function eq(a,b)if type(a)~=type(b) then return false elseif type(a)~='table' then return a==b end
 for k,v in pairs(a)do if not eq(v,b[k]) then return false end end;for k in pairs(b)do if a[k]==nil then return false end end;return true end
local function step(w)
 if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w)end
 local t=assert(T.start(w));if t.phase=='choice' and t.choice_kind=='community' then
  return assert(T.resolve_community(w,t.choice_id,'delegate',yes)) end
 return assert(T.advance_detached(w,yes))
end
local saved;sys={save=function(_,x)saved=copy(x);return true end,load=function()return copy(saved)end}
local kit='citizen_grazer_upright_tools'
for _,v in ipairs{
 {1047290,99,1,86,1985328712},
 {3874973,171,3,218,1382308455},
 {104729,109,1,97,466444056},
} do
 local w=assert(W.new_standard(v[1],true,true))
 while w.meta.year<v[2]do w=step(w) end
 local function check(w)
  local l=w.civilization.figures.lines[v[3]];local p=l.people[1]
  assert(p.portrait.k==v[5] and p.adult_year<=v[2] and l.portrait_base.body=='grazer_upright')
  local before=E.Save.boundary_stamp(w);local f=assert(P.describe(l,p))
  local d=assert(S.resolve(w,l,p,{year=v[2],id=v[4]}))
  assert(d.source==v[4] and d.material_source==v[4] and d.material=='local_stock' and d.kit==1 and P.civic_image(l,p,d)==kit)
  assert(not S.resolve(w,l,p,{year=v[2],id=v[4]-1}))
  for _,dims in ipairs{{130,180},{190,220}}do
   sprites={};local _,normal=P.draw(l,p,0,0,190,nil,{w=dims[1],h=dims[2],citizen=true},v[2])
   assert(sprites.grazer_upright and not sprites[kit]);local n=sprites.grazer_upright
   sprites={};local _,with=P.draw(l,p,0,0,190,d,{w=dims[1],h=dims[2],citizen=true},v[2])
   local body,gear=assert(sprites.grazer_upright),assert(sprites[kit])
   assert(eq(normal,with) and eq(f,with) and eq(n.family_ink,body.family_ink)
    and eq(n.figure_mark,body.figure_mark) and eq(n.size,body.size) and math.abs(body.size.x-gear.size.x)<1e-8 and math.abs(body.size.y-gear.size.y)<1e-8)
   assert(body.tex=='figure_grazer_upright' and gear.tex=='figure_grazer_upright')
   assert(gear.pt.x==0 and gear.pt.y==0,'native transparent plate must cover the unchanged body exactly')
  end
  local bad=copy(d);bad.material_source=v[4]-1;assert(not P.civic_image(l,p,bad))
  local age=p.adult_year;p.adult_year=v[2]+1
  assert(not P.civic_image(l,p,d));p.adult_year=age
  local event;for _,e in ipairs(w.chronicle.entries)do if e.id==v[4] then event=e end end
  local o=assert(event).society_id;event.society_id='other'
  assert(not S.resolve(w,l,p,{year=v[2],id=v[4]}));event.society_id=o
  assert(E.Save.boundary_stamp(w)==before)
  print('EARLY GRIP',v[1],l.name,p.name,p.id,p.portrait.k,v[2],v[4],before)
 end
 check(w);assert(E.Save.save(w,'grip'));local again=assert(E.Save.load('grip'));assert(E.Save.boundary_stamp(w)==E.Save.boundary_stamp(again));check(again)
end
print('UPRIGHT GRAZER EARLY GRIP PASS')
