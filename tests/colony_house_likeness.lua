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
local seen_b,seen_d,towns,extra_b,extra_d={},{},{},0,0
local oldstep=F.step
F.step=function(w,y)
 local budget=require("tests.colony_sample_budget").before(w,y)
 oldstep(w,y)
 local q=w.civilization.figures and w.civilization.figures.colonies
 if q then
  local used={}
  for _,e in ipairs(q.events)do if e.year==y and (e.kind=='birth' or e.kind=='death') then
   local id=w.meta.seed..':'..e.figure_id..':'..y;local t
   for _,v in ipairs(w.civilization.settlements)do if v.id==e.settlement_id then assert(not t);t=v end end
   assert(t and e.society_id==t.civilization_id)
   local z=used[t] or {birth=0,death=0};used[t]=z;z[e.kind]=z[e.kind]+1
   budget(t,e,z[e.kind])
   for _,ln in ipairs(w.civilization.figures.lines) do assert(ln.settlement_id~=e.settlement_id) end
   local m=tonumber(e.figure_id:match('%.(%d+)$'))
   if e.kind=='birth' then if m>32 and not seen_b[id] then extra_b=extra_b+1 end;seen_b[id]=true
   else if m>32 and not seen_d[id] then extra_d=extra_d+1 end;seen_d[id]=true end
  end end
 end
end
local any,large,cases=0,0,0
local function route(w,ln)
 local c=w.civilization;local reg=c.figures;local origin,idx
 for i,v in ipairs(reg.lines)do if v.species_id==ln.species_id and v.society_id==ln.society_id then assert(not idx);origin,idx=v,i end end
 local start=E.Save.boundary_stamp(w)
 local self={world=w,world_index=1,view='history',figure_line=idx,figure_person=1,nodes={},buttons={}}
 assert(H.action(self,'colony_open'));local group=H.lines(w)
 for i=1,#group do if group[i]==ln then break elseif group[i].society_id==ln.society_id and group[i].species_id==ln.species_id then assert(H.action(self,'colony_next')) end end
 local labels,btn={},{}
 local g={width=960,height=540,margin=12}
 local function metric(kind,x,y,a,b,v)if os.getenv('EON_LOCAL_LAYOUT') then print('METRIC',g.width,kind,x,y,a or 0,b or 0,v or '-')end end
 local function text(_,x,y,v,scale) labels[v]=true;metric('text',x,y,scale,0,v);return{}end
 local function button(_,x,y,wd,ht,v,id)btn[id]=true;metric('button',x,y,wd,ht,v);return{}end
 local function box(_,x,y,wd,ht) metric('box',x,y,wd,ht);return{}end
 local function render(w,origin,line,member,index,x,y,d,fit)
  metric('portrait',x,y,fit and fit.w or d,fit and fit.h or d,member.name)
  return A.draw_colony(w,origin,line,member,index,x,y,d,fit)
 end
 local function draw()
  self.nodes,self.buttons,paints,labels,btn={},{},{},{},{}
  assert(H.draw(self,g,text,button,{},box,render))
 end
 local f=A.colony_likeness(w,origin,ln,ln.people[1],1)
 draw();assert(btn.colony_tree and btn.colony_origin)
 if f then
  assert(#paints>0 and paints[1].file==f.file)
  assert(paints[1].figure_ink.w==f.pose and paints[1].family_ink.w==f.variation)
  assert(ln.people[1].portrait.k~=origin.people[1].portrait.k)
 else assert(#paints==0 and labels['Облик не установлен']) end
 -- No unsupported or proxy plate in this same *visible* local card.
 local oldbody=origin.portrait_base.body;origin.portrait_base.body=nil;draw()
 assert(#paints==0 and labels['Облик не установлен']);origin.portrait_base.body=oldbody
 assert(H.action(self,'colony_tree'));draw()
 local tree=self.colony_page.tree;local pg=assert(Tree.page(tree,w.meta.year))
 assert(tree.line==ln and pg.selected==1 and #pg.edges>0 and btn.figure_tree_back)
 local child=assert(pg.edges[1][2])
 for _,edge in ipairs(pg.edges)do local _,p=K.links(ln,w.meta.year);assert(p(edge[2])==edge[1]) end
 assert(H.action(self,'figure_tree_node_'..child));assert(tree.focus==child)
 assert(H.action(self,'figure_tree_story') and self.colony_page.p==child)
 g.width=1200;draw();assert(labels[ln.people[child].name])
 local f2=A.colony_likeness(w,origin,ln,ln.people[child],child)
 if f2 and f then assert(f2.file==f.file and not same(f2,f) and f2.pose~=f.pose and f2.family[1]==f.family[1]);assert(#paints>0) end
 if #ln.people>32 then
  local late;for n=33,#ln.people do if ln.people[n].status=='dead' then late=n;break end end
  assert(late,'no real completed late life')
  while self.colony_page.p~=late do assert(H.action(self,'colony_next_person')) end
  local lp=ln.people[late];assert(lp.end_reason=='death' and lp.children==nil and lp.aging_year==nil)
  local _,parentOf=K.links(ln,w.meta.year);local parent=assert(parentOf(late))
  assert(ln.people[parent].id==lp.parent_id and H.action(self,'colony_tree'))
  draw();local tree=self.colony_page.tree;local pg=assert(Tree.page(tree,w.meta.year))
  assert(pg.selected==late and pg.parent==parent and pg.by_index[parent] and pg.by_index[late])
  assert(H.action(self,'figure_tree_node_'..parent) and H.action(self,'figure_tree_story') and self.colony_page.p==parent)
  print('LATE',w.meta.seed,lp.id,lp.name,lp.birth_year,lp.death_year,lp.parent_id,'preserved')
 end
 assert(H.action(self,'colony_origin') and not self.colony_page and self.figure_line==idx and self.figure_person==1)
 -- Fail closed on identity substitutions and a damaged local observation.
 assert(not A.colony_likeness(w,origin,ln,origin.people[1],1))
 local p=ln.people[1]
 if f then
  local kk=p.portrait.k;p.portrait.k=origin.people[1].portrait.k;assert(not A.colony_likeness(w,origin,ln,p,1));p.portrait.k=kk
  local old=ln.colony.observer.person_id;ln.colony.observer.person_id=origin.people[1].id
  assert(not A.colony_likeness(w,origin,ln,p,1));ln.colony.observer.person_id=old
  local old=origin.portrait_base.body;origin.portrait_base.body=nil;assert(not A.colony_likeness(w,origin,ln,p,1));origin.portrait_base.body=old
  local sid=origin.species_id;origin.species_id='wrong_species';assert(not A.colony_likeness(w,origin,ln,p,1));origin.species_id=sid
  assert(not A.colony_likeness(w,dup(origin),ln,p,1),'unregistered copy of original house')
  local prev=origin.founding.year;origin.founding.year=w.meta.year+1;assert(not A.colony_likeness(w,origin,ln,p,1));origin.founding.year=prev
  local child=ln.people[2];local old_parent=child.parent_id;child.parent_id=origin.people[1].id
  assert(not A.colony_likeness(w,origin,ln,child,2));child.parent_id=old_parent
  local q=p.adult_year;p.adult_year=w.meta.year+1;assert(not A.colony_likeness(w,origin,ln,p,1));p.adult_year=q
 end
 assert(E.Save.boundary_stamp(w)==start)
 return f and f.file or 'unrecorded',#pg.edges
end
for _,pair in ipairs({{3874973,152},{87867631,244},{15050,185}})do
 local seed,target=unpack(pair);local w=assert(W.new_standard(seed,true,true))
 local control=assert(W.new_standard(seed,true,true));control.civilization.colony_houses_version=nil
 local turns=0
 while w.meta.year<target and turns<70 do
  w,control=step(w),step(control);turns=turns+1
  local h=w.civilization.figures;local q=h and h.colonies
  if h then h.colonies=nil end;w.civilization.colony_houses_version=nil
  assert(same(w,control),'world diverged '..seed..':'..turns)
  w.civilization.colony_houses_version=1;if h then h.colonies=q end
 end
 local q=w.civilization.figures.colonies
 for index,l in ipairs(q.lines)do
  local ar=l.archive;assert(ar and ar.next_ordinal==#l.people+1 and #ar.active<=32)
  local ids={};for _,i in ipairs(ar.active) do assert(not ids[i]);ids[i]=true end
  local known,parent_of=K.links(l,w.meta.year)
  for i,p in ipairs(l.people) do assert(known(i)==p and p.id==l.id..'.'..i and not not ids[i]==(p.status=='resident'))
   if i>1 then assert(parent_of(i) and l.people[parent_of(i)].id==p.parent_id) end end
  if #l.people>32 then large=large+1 end
  if #l.people>=3 and (index==1 or #l.people>32)then
   local body,edges=route(w,l);cases=cases+1;if body~='unrecorded' then any=any+1 end
   assert(E.Save.save(w,'portrait'));local read=assert(E.Save.load('portrait'))
   assert(same(read.civilization.figures,w.civilization.figures))
   local b,e=route(read,read.civilization.figures.colonies.lines[index]);assert(b==body and e==edges)
   print('READ',seed,w.meta.year,l.name,l.species_id,l.colony.region_id,body,'person',l.people[1].name,'total',#l.people,'live',#ar.active,'edges',edges,'turns',turns)
  end
 end
end
assert(any>=2 and large>0 and extra_b>0)
print('PASS',cases,'restored cards and trees;',large,'histories beyond 32;',extra_b,'births',extra_d,'deaths of people after ordinal 32')
