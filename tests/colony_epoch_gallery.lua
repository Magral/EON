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
for _,k in ipairs({'move_below','move_above','set_color','set_scale','set_size_mode','set_size','set_material','set_clipping_mode','set_clipping_visible','set_parent'})do gui[k]=function()end end
local function step(w)
 local r=assert(T.start(w));while r.phase=='seeking' do w,r=T.advance_detached(w,yes);assert(w,r) end
 if r.choice_kind=='creator' then assert(E.Creator.choose(w,r.choice_id,'observe'));E.Chronicle.collect(w)
 elseif r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',yes)) end
 return w
end
local Epoch=require'scripts.figure_epoch_style'
local function town(w,rid)
 local q=w.civilization.figures.colonies;local l
 for _,v in ipairs(q.lines) do if v.colony.region_id==rid then l=v end end
 assert(l);for i,o in ipairs(w.civilization.figures.lines) do if o.society_id==l.society_id then return l,o,i end end
end
local function read(w,rid,index,files,years)
 local l,o,i=town(w,rid);local p=l.people[index];assert(p)
 local mark=E.Save.boundary_stamp(w);local before=Epoch.history(w,o,o.people[1])
 local r=Epoch.colony_history(w,o,l,p,index);assert(#r==#files,'missing look '..w.meta.year..':'..rid..':'..index)
 local valid=A.colony_likeness(w,o,l,p,index)
 local s={world=w,world_index=1,figure_line=i,view='history',nodes={},buttons={}}
 assert(H.action(s,'colony_open'))
 local houses=H.lines(w)
 for _,z in ipairs(houses) do
  if z==l then break end
  if z.society_id==o.society_id and z.species_id==o.species_id then assert(H.action(s,'colony_next')) end
 end
 for j=2,index do assert(H.action(s,'colony_next_person')) end
 local labels,buttons,nodes
 local function draw(width)
  labels,buttons,nodes,paints={},{},{},{};s.nodes={};s.buttons={}
  local function text(_,x,y,v) assert(x>0 and x<width and y>24 and y<540);labels[v]=true end
  local function button(_,x,y,wd,ht,v,id) assert(x-wd/2>=0 and x+wd/2<=width);buttons[id]=true end
  local function box(_,x,y,wd,ht) assert(x-wd/2>=0 and x+wd/2<=width and ht>0) end
  assert(H.draw(s,{width=width,height=540,margin=12},text,button,{},box))
  for _,node in ipairs(paints) do nodes[node.file]=node end
 end
 for j,row in ipairs(r) do
  assert(row.image==files[j] and row.year==years[j] and row.person_id==p.id and row.portrait_key==p.portrait.k)
  assert(row.year>=p.adult_year and (not p.death_year or row.year<p.death_year))
 end
 for _,width in ipairs({960,1200}) do
  draw(width);assert(buttons.colony_epoch and labels[p.name] and nodes[files[#files]]
   and labels['Год '..years[#years]..' · оснастка общества'])
  assert(H.action(s,'colony_epoch'));draw(width)
  assert(buttons.colony_epoch_back and #s.nodes>=#files and labels['ОБЛИК ПО ЭПОХАМ'])
  assert(nodes[valid.body].figure_ink.w==valid.pose and nodes[valid.body].family_ink.w==valid.variation)
  for _,file in ipairs(files) do assert(nodes[file],file) end
  for _,row in ipairs(r) do assert(labels['ГОД '..row.year] and labels[row.outfit.style]) end
  assert(H.action(s,'colony_epoch_back'));draw(width);assert(buttons.colony_tree and not buttons.colony_epoch_back)
 end
 -- Real same-world tree, same person, no different origin-family portrait.
 assert(H.action(s,'colony_tree'));draw(960)
 assert(s.colony_page.tree.line==l and s.colony_page.tree.focus==index)
 assert(H.action(s,'figure_tree_back'))
 assert(#Epoch.colony_history(w,o,l,o.people[1],1)==0)
 local prev=p.portrait.k;p.portrait.k=o.people[1].portrait.k;assert(#Epoch.colony_history(w,o,l,p,index)==0);p.portrait.k=prev
 local society
 for _,v in ipairs(w.civilization.societies) do if v.id==l.society_id then society=v end end
 local tech=society.technologies;society.technologies={}
 assert(#Epoch.colony_history(w,o,l,p,index)==0,'regions or outfits do not invent a technology')
 society.technologies=tech
 -- One genuine world milestone cannot be replaced by an ambiguous duplicate.
 local final=r[#r].outfit.source
 for _,e in ipairs(w.chronicle.entries) do
  if e.id==final then
   w.chronicle.entries[#w.chronicle.entries+1]=dup(e)
   for _,v in ipairs(Epoch.colony_history(w,o,l,p,index)) do assert(v.outfit.source~=final) end
   w.chronicle.entries[#w.chronicle.entries]=nil;break
  end
 end
 if index>32 then assert(p.status=='dead' and p.end_reason=='death' and p.aging_year==nil and l.archive.next_ordinal==#l.people+1) end
 local a=p.adult_year;p.adult_year=w.meta.year+5;assert(#Epoch.colony_history(w,o,l,p,index)==0);p.adult_year=a
 local death=p.death_year;local status=p.status
 p.status='dead';p.death_year=r[#r].year
 for _,z in ipairs(Epoch.colony_history(w,o,l,p,index))do assert(z.year<r[#r].year) end
 p.death_year=death;p.status=status
 assert(same(before,Epoch.history(w,o,o.people[1])) and E.Save.boundary_stamp(w)==mark)
 print('COLONY LOOKS',w.meta.seed,w.meta.year,l.name,rid,index,p.name,p.portrait.k,p.adult_year,p.death_year or 0,table.concat(files,' / '),table.concat(years,' / '))
 return r
end
for _,case in ipairs({
 {3874973,182,{{81,2,{'citizen_filter_risen_net','citizen_filter_risen_metal'},{138,147}},{113,4,{'citizen_filter_risen_metal','citizen_filter_risen_city'},{165,177}}}},
 {3874973,229,{{81,2,{'citizen_filter_risen_net','citizen_filter_risen_metal'},{138,147}},{81,37,{'citizen_filter_risen_city'},{222}}}},
 -- Fresh demographics: both epochs occur, but not during the same person's life.
 {87867631,175,{{111,1,{'citizen_mobile_frond_tools','citizen_mobile_frond_cultivation'},{146,147}},
                 {111,2,{'citizen_mobile_frond_cultivation','citizen_mobile_frond_metal'},{162,175}}}},
 {15050,260,{{28,2,{'citizen_filter_swimming_bed','citizen_filter_swimming_metal'},{165,178}}}},
}) do
 local w=assert(W.new_standard(case[1],true,true));while w.meta.year<case[2] do w=step(w) end
 assert(w.meta.year==case[2])
 assert(E.Save.save(w,'gallery'));local restored=assert(E.Save.load('gallery'))
 for _,sample in ipairs(case[3]) do
  local a=read(w,unpack(sample));local b=read(restored,unpack(sample));assert(same(a,b))
  if case[1]==87867631 and case[2]==175 then
   for _,world in ipairs({w,restored}) do
    local l=town(world,111);local p=l.people[sample[2]]
    if sample[2]==1 then
     assert(p.name=='Саиун' and p.portrait.k==2136208062 and p.adult_year==146)
     assert(p.status=='dead' and p.end_reason=='death' and p.death_year==173)
     for _,row in ipairs(a) do assert(row.year<173 and row.image~='citizen_mobile_frond_metal') end
    else
     assert(sample[2]==2 and p.name=='Севан' and p.portrait.k==1280119301)
     assert(p.status=='resident' and p.adult_year==156 and not p.death_year)
     assert(Tree.index(l,175).parents[2]==1 and a[1].basis=='birth')
    end
   end
  end
  if case[1]==3874973 and case[2]==229 and sample[2]==2 then
   assert(a[1].child_index and not a[1].kin_id and a[1].basis=='birth','true compact birth after ring eviction')
  end
 end
end
print('LOCAL WARDROBE PASS')
