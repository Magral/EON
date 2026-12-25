-- Real ordinary model cohort and read-only art; no inferred species anatomy.
local E=require'scripts.eon';local W=require'scripts.world_slots';local T=require'scripts.civilization_turn'
local A=require'hybrid.local_nornik_study';local C=require'scripts.local_nornik_cohort';local F=require'hybrid.story_fauna'
local function copy(t)if type(t)~="table"then return t end;local o={}for k,v in pairs(t)do o[k]=copy(v)end;return o end
local function clock(w)return w.meta.year*4+(w.planet.climate.season_index-1)end
local function yes()return true end
local function through(w,at)
 while clock(w)<at do
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,'observe'));E.Chronicle.collect(w)end
  local r=assert(T.start(w))
  if r.phase=='choice' and r.choice_kind=='community' then w=assert(T.resolve_community(w,r.choice_id,'delegate',yes))
  else w=assert(T.advance_detached(w,yes)) end
 end
 return w
end
local w=through(assert(W.new_standard(235245964,true,true)),112)
assert(C.read(w).status=="active" and not A.read(w,"burrower_s13"))
w=through(w,120)
local c=assert(C.read(w));assert(c.status=="verified" and c.proof.A.tick==105 and c.proof.B.tick==113
 and c.proof.B.parent==c.proof.A.id and c.proof.last.a>0 and c.proof.last.b>0)
local d=assert(A.read(w,"burrower_s13"));local stamp=assert(E.Save.boundary_stamp(w))
assert(d.evidence.site==100 and d.evidence.origin==26 and d.evidence.verified==30)
assert(not A.read(w,"burrower") and not A.read(w,"burrower_s999") and not A.read(w,"grazer"))
local corrupt=copy(w);corrupt.chronicle[C.KEY].proof.B.parent="unrelated";assert(not A.read(corrupt,"burrower_s13"))
local absent=copy(w);absent.chronicle[C.KEY]=nil;assert(not A.read(absent,"burrower_s13"))
local n=0
for i,p in ipairs(d.base.parts)do
 local q=d.braced.parts[i];assert(p.sprite==q.sprite)
 if p.sprite=="burrow_fore" then
  n=n+1;assert(q.h<p.h and q.w>p.w and p.x==q.x and p.angle==q.angle
    and math.abs((p.y-p.h*.5)-(q.y-q.h*.5))<1e-10)
 else for k,v in pairs(p)do assert(q[k]==v)end end
end
assert(n==2 and #d.base.parts==#d.braced.parts and d.base.ratio==d.braced.ratio)
local species
for _,z in ipairs(w.planet.biosphere.species)do if z.id=="burrower_s13" then species=z end end
local source,ratio,tint=F.shape(species,w.meta.seed);assert(source=="burrow")
local nodes
local function vec(a,b,c,d)return{x=a or 0,y=b or 0,z=c or 0,w=d or 0}end
local vg,gg=vmath,gui
vmath={vector3=vec,vector4=vec}
local function node(p,s)local n={pos=p,size=s};nodes[#nodes+1]=n;return n end
local function set(k)return function(n,a)n[k]=a end end
gui={PIVOT_CENTER="C",PIVOT_W="W",PIVOT_S="S",new_box_node=node,set_texture=set("texture"),play_flipbook=set("image"),
 set_color=set("color"),set_scale=set("scale"),set_rotation=set("rotation"),set_pivot=set("pivot"),set_parent=set("parent"),set_inherit_alpha=function()end}
local function box(s,x,y,ww,hh,c)return node(vec(x,y),vec(ww,hh))end
local function label(s,x,y,t,f,c)
 local n=node(vec(x,y),vec());n.text=t;n.font=f
end
for _,W in ipairs{960,1200}do
 local margin=math.max(14,.018*W);local ww=W-W*.62-2*margin-28-14
 nodes={};local s={world=w,nodes={}}
 assert(A.draw(s,"burrower_s13",ww*.5,51,ww,102,{box=box,text=label,colors={}}))
 local paws,roots,legs,captions={},{},0,{}
 for _,n in ipairs(nodes)do
  if n.image=="morph_blank" then roots[#roots+1]=n end
  if n.image=="burrow_fore" then if n.parent then legs=legs+1 else paws[#paws+1]=n end end
  if n.text then
   captions[#captions+1]=n.text
   local count=0;for _ in n.text:gmatch("[^\128-\191]")do count=count+1 end
   local width=count*10.84375*n.font*1.3
   assert(n.pos.x-width*.5>=-1 and n.pos.x+width*.5<=ww+1)
  end
 end
 assert(#roots==2 and legs==4 and #paws==2 and roots[1].size.x==roots[2].size.x and roots[1].size.y==roots[2].size.y)
 assert(paws[1].size.y>paws[2].size.y and paws[1].size.x<paws[2].size.x
  and math.abs((paws[1].pos.y-paws[1].size.y*.5)-(paws[2].pos.y-paws[2].size.y*.5))<1e-9)
 local labels=table.concat(captions,"|");assert(labels:find("ЭСКИЗ, НЕ ИЗМЕРЕНИЕ",1,true) and labels:find("ЧАСТЬ ПОТОМКОВ",1,true))
 assert(not A.draw(s,"burrower",0,0,ww,102,{box=box,text=label,colors={}}))
 print("NOR-STUDY",W,paws[1].size.x,paws[1].size.y,paws[2].size.x,paws[2].size.y,stamp)
end
gui,vmath=gg,vg
local a,b,tt=F.shape(species,w.meta.seed);assert(a==source and b==ratio and tt[1]==tint[1] and tt[2]==tint[2] and tt[3]==tint[3])
assert(E.Save.boundary_stamp(w)==stamp)
print("PASS: verified linked local model cohorts A/B; same source silhouette, non-fore parts and save; measured illustration bounds only")
