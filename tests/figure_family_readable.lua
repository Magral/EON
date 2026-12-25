-- Two actual houses and one local house. The old renderer can be supplied
-- via EON_TREE_AB for a source-only A/B capture; no GUI stub is a game frame.
local E=require'scripts.eon';local W=require'scripts.world_slots';local Tree=require'scripts.figure_family_tree';local F=require'scripts.figures_reader'
local K=require'scripts.figure_kin_story';local P=require'hybrid.figure_portrait';local Era=require'scripts.figure_epoch_style';local C=require'scripts.colony_house_reader'
local legacy=os.getenv('EON_TREE_AB');local Old=legacy and assert(loadfile(legacy))() or nil
local colors={selected={.96,.71,.37,1},accent={.30,.75,.70,1},muted={.52,.68,.72,1},text={.80,.87,.88,1},panel={.06,.09,.13,1},panel_alt={.08,.12,.17,1},border={.14,.28,.31,1}}
local function v(x,y,z,w)return{x=x or 0,y=y or 0,z=z or 0,w=w or 0}end
vmath={vector3=v,vector4=v}
local function vec(a)return table.concat({a.x,a.y,a.z,a.w},',')end
local function set(k)return function(n,a)n[k]=a end end
local nodes,draws
local function node(p,s)local n={pos=p,size=s};nodes[#nodes+1]=n;return n end
local function box(s,x,y,w,h,c)local n=node(v(x,y),v(w,h));n.color=c;s.nodes[#s.nodes+1]=n;return n end
local function text(s,x,y,t,f,c)local n={pos=v(x,y),text=t,scale=f,color=c};nodes[#nodes+1]=n;s.nodes[#s.nodes+1]=n end
local function button(s,x,y,w,h,label,action,on)
 local n=box(s,x,y,w,h,colors.border);box(s,x,y,w-2,h-2,colors.panel_alt);text(s,x,y,label,.54,on and colors.selected or colors.text)
 s.buttons[#s.buttons+1]={node=n,action=action}
end
local function color(n)return n.color and (n.color.x and vec(n.color) or table.concat(n.color,',')) or '1,1,1,1' end
local function abs(n)
 local f=type(n.scale)=='table' and n.scale.x or 1
 if not n.parent then return n.pos.x,n.pos.y,f end
 local px,py,pf=abs(n.parent);if n.keep then return n.pos.x,n.pos.y,pf*f end
 return px+n.pos.x*pf,py+n.pos.y,pf*f
end
local function clip(n)if n.mask then return n end;if n.parent then return clip(n.parent)end end
local mock=setmetatable({new_box_node=node,set_texture=set('texture'),play_flipbook=set('image'),set_position=set('pos'),set_size=set('size'),
 set_parent=function(n,p,k)n.parent=p;n.keep=k end,set_scale=set('scale'),set_material=set('material'),set_color=set('color'),
 set_clipping_mode=function(n)n.mask=true end,set_clipping_visible=set('visible'),get_size=function(n)return n.size end,
 set=function(n,k,a)n[k]=a end,get_screen_position=function(n)return n.pos end,
 delete_node=function(n)assert(not n.deleted);n.deleted=true end
},{__index=function()return function()end end})
local function glyph(s)local n=0 for _ in s:gmatch('[^\128-\191]')do n=n+1 end;return n end
local function index(l,p)return assert(tonumber(p.id:match('%.(%d+)$')))end
local function ties(view)
 local out={};for _,e in ipairs(view.edges)do out[#out+1]=e[1]..'>'..e[2]end;return table.concat(out,',')
end
local function draw(w,l,focus,width,mode,origin)
 local t={line=l,focus=focus};local engine=mode=='old' and Old or Tree;local pg=assert(engine.page(t,w.meta.year))
 nodes,draws={},{};gui=mock;local s={world=w,nodes={},buttons={}}
 local u={box=box,text=text,button=button,colors=colors}
 if origin then u.local_look=function(p,i)local f=P.colony_likeness(w,origin,l,p,i);return f and {body=f.body,eligible=true}end end
 u.portrait=function(line,p,x,y,d,look,fit,year)
  assert(line==l and l.people[index(l,p)]==p)
  local n,f
  if origin then n,f=P.draw_colony(w,origin,l,p,index(l,p),x,y,d,fit,nil)
  else
   local when,era=Era.personal_look(w,l,p,nil,true)
   assert(year==(when and when.year) and (look and look.source)==(era and era.source) and (look and look.year)==(era and era.year))
   n,f=P.draw(l,p,x,y,d,look,fit,year)
  end
  assert(n and f and (f.file==f.body or not f.body))
  local member=pg.by_index[index(l,p)];assert(member)
  if fit.tree_large then
   assert(not fit.citizen or not fit.swimmer_thumb and not fit.grazer_thumb)
   if fit.swimmer_thumb or fit.grazer_thumb then assert(n.mask and n.visible==false)end
  end
  draws[#draws+1]={id=p.id,key=p.portrait.k,year=year,era=look and look.source,large=fit.tree_large,fit=fit,root=n,x=x,y=y}
  return n,f
 end
 engine.draw(s,{width=width,height=540,margin=math.max(14,.018*width)},{line=l},pg,u)
 local actions,frames={},{}
 for _,b in ipairs(s.buttons)do
  actions[#actions+1]=b.action
  local i=tonumber(b.action:match('^figure_tree_node_(%d+)$'))
  if i then assert(pg.by_index[i] and not frames[i]);frames[i]=b.node end
 end
 assert(#pg.nodes>1 and #pg.edges==#pg.nodes-1)
 local known,parent_of=K.links(l,w.meta.year)
 for _,e in ipairs(pg.edges)do assert(known(e[1]) and known(e[2]) and parent_of(e[2])==e[1])end
 for _,q in ipairs(pg.nodes)do
  local f=assert(frames[q.index]);assert(f.pos.x-f.size.x/2>=0 and f.pos.x+f.size.x/2<=width and f.pos.y-f.size.y/2>104)
  for _,o in ipairs(pg.nodes)do if o.index~=q.index then local z=frames[o.index]
   assert(math.abs(f.pos.x-z.pos.x)>=(f.size.x+z.size.x)/2 or math.abs(f.pos.y-z.pos.y)>=(f.size.y+z.size.y)/2,'overlapping hit targets')end end
 end
 if mode=='new'then
  local large=0
  for _,a in ipairs(draws)do if a.large then large=large+1;assert(a.fit.w>=60 and a.fit.h==a.fit.w) end end
  assert(large==#pg.nodes)
  local exists={};for _,n in ipairs(nodes)do if n.text then exists[n.text]=true end end
  for _,q in ipairs(pg.nodes)do
   local frame=assert(frames[q.index]);local labels=0
   for _,n in ipairs(nodes)do if n.text and math.abs(n.pos.x-frame.pos.x)<frame.size.x*.5 and math.abs(n.pos.y-frame.pos.y)<frame.size.y*.5 then
    local estimate=glyph(n.text)*10.84375*1.3*n.scale
    assert(math.abs(n.pos.x-frame.pos.x)+estimate*.5<=frame.size.x*.5+1,"text outside card: "..n.text);labels=labels+1
   end end
   assert(labels>=3)
   local p=q.person
   if q.birth then
    assert(parent_of(q.index) and p.birth_year==p.first_seen and q.birth==p.birth_year)
    local last=p.death_year or p.status=='resident' and w.meta.year
    local age=type(last)=='number' and last-q.birth
    assert(exists['Рожд. '..q.birth..(age and (' · '..age..' л.') or ' г.')] or age and exists['Рожд. '..q.birth..' г.'] and exists[age..' л.'])
   else assert(exists['Запись '..p.first_seen..' г.'])end
  end
  assert(exists['Золотые линии: родитель и дети выбранного. Рожд. — рождение; запись — первая фиксация. Облики — реконструкции.'])
 end
 if legacy then
  print('SCENE',w.meta.seed,l.name,focus,width,mode,E.Save.boundary_stamp(w))
  for _,n in ipairs(nodes)do if not n.deleted then
   local x,y,f=abs(n)
   if n.text then print('TEXT',x,y,n.text,n.scale,color(n))
   elseif n.image then local c=clip(n);if c then print('CLIP_SPRITE',x,y,n.size.x,n.size.y,n.texture,n.image,color(n),f,c.pos.x,c.pos.y,c.size.x,c.size.y)
    else print('SPRITE',x,y,n.size.x,n.size.y,n.texture,n.image,color(n),f)end
   elseif not n.mask then print('BOX',x,y,n.size.x,n.size.y,color(n))end
  end end
  print('END');io.flush()
 end
 return table.concat(actions,'|'),ties(pg),frames,draws
end
local function navigate(w,l,focus)
 local year=w.meta.year;local _,parent_of=K.links(l,year);local chain={};local i=focus
 while i do table.insert(chain,1,i);i=parent_of(i)end
 local t={line=l,focus=chain[1]};assert(Tree.page(t,year))
 for j=2,#chain do assert(Tree.choose(t,year,chain[j]));assert(Tree.page(t,year).parent==chain[j-1])end
 for j=#chain,2,-1 do assert(Tree.previous(t,year) and t.focus==chain[j-1])end
 assert(not Tree.previous(t,year))
end
local function negative(w,l,focus)
 local function copy(t)if type(t)~="table"then return t end;local o={}for k,v in pairs(t)do o[k]=copy(v)end;return o end
 local bad=copy(l);bad.people[focus].relation="apprentice"
 local pg=assert(Tree.view(bad,focus,w.meta.year));assert(not pg.parent and not pg.by_index[focus].birth)
 local page=assert(Tree.page({line=l,focus=focus},w.meta.year));local s={world=w,nodes={},buttons={}}
 nodes={};gui=mock;local u={box=box,text=text,button=button,colors=colors}
 u.portrait=function(line,p,x,y,d,look,fit,year)
  if fit.tree_large and p==l.people[focus]then return nil end
  return P.draw(line,p,x,y,d,look,fit,year)
 end
 Tree.draw(s,{width=960,height=540,margin=17.28},{line=l},page,u)
 local lost,deleted,action=false,0,false
 for _,n in ipairs(nodes)do if n.text=="Облик не установлен"then lost=true end;if n.deleted then deleted=deleted+1 end end
 for _,b in ipairs(s.buttons)do if b.action=="figure_tree_node_"..focus then action=true end end
 assert(lost and deleted==2 and action)
end
local function run(seed,year,focus)
 local w=assert(W.new_standard(seed,true,true));local r=E.RNG.for_biosphere(w);while w.meta.year<year do E.Biosphere.season_step(w,r);w.rng_states.biosphere=r:get_state();if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w)end end
 local stamp=E.Save.boundary_stamp(w);local l=F.lines(w)[1];local p=l.people[focus]
 assert(seed==3874973 and p.name=='Вейун' and p.portrait.k==714938123 or seed==104729 and p.name=='Севам' and p.portrait.k==1757838942)
 navigate(w,l,focus)
 negative(w,l,focus)
 local function sample(line,i,origin)
  for _,width in ipairs{960,1200}do
   local ab,tb,fb,db=draw(w,line,i,width,'new',origin)
   if Old then
    local aa,ta,fa,da=draw(w,line,i,width,'old',origin);assert(aa==ab and ta==tb)
    for key,n in pairs(fa)do assert(fb[key] and fb[key].size.y>n.size.y)end
    local old,new={},{};for j=2,#da do old[da[j].id]=da[j]end;for j=2,#db do new[db[j].id]=db[j]end
    for id,n in pairs(new)do assert(old[id] and n.key==old[id].key and n.year==old[id].year and n.era==old[id].era and n.fit.w>old[id].fit.w)end
   end
  end
 end
 sample(l,focus)
 if seed==3874973 then for _,local_line in ipairs(C.lines(w))do if local_line.name=='Нелорир'then navigate(w,local_line,2);sample(local_line,2,l)end end end
 assert(E.Save.boundary_stamp(w)==stamp);print('PASS',seed,year,focus,l.name,stamp);io.flush()
end
run(3874973,182,43);run(104729,118,2)
