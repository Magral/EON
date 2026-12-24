local E=require "scripts.eon"
local W,T=require "scripts.world_slots",require "scripts.civilization_turn"
local Civic=require "scripts.civic_illustration"
-- Exact ordinary saves and source-side GUI contracts; not native images.
local function verify(seed,id,mature,prior,prior_turns)
local expected=mature and ({[3874973]={250,43,"17d1c655",1,12,1},
    [1865790641]={330,58,"25160f1e",2,11,-1}})[seed]
    or ({[3874973]={182,24,"6a8da41c",0},[69651375]={246,35,"47c75b3a",0}})[seed]
local w=prior or assert(W.new_standard(seed,true,true))
local turns=prior_turns or 0
repeat
 local r=assert(T.start(w)); turns=turns+1;assert(turns<=expected[2])
 while r.phase=="seeking" do w,r=T.advance_detached(w,function()return true end);assert(w,r) end
 if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
 elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",function()return true end))
 else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet",r.phase) end
until w.meta.year>=expected[1]
assert(w.meta.year==expected[1] and w.planet.climate.season_index==1 and turns==expected[2] and E.Save.boundary_stamp(w)==expected[3])
local site=w.planet.map.regions[id]
local t,s=E.Civilization.region(w,id)
local token
for _,v in ipairs(w.planet.biosphere.species)do if v.id==s.species_id then token=v end end
local body,ratio,year=Civic.local_resident_plate(w,site,t,s,token)
assert(t and s and body and site.biome=="ocean")
print("REAL",site.biome,t.id,t.population,s.id,s.technology.era,body,ratio,year)

local p=assert(Civic.profile(w,site,t,s));assert(p.local_plate==body and p.swimmer_ratio and p.ice==0 and s.technology.era==expected[4])
local function v(...)
 local a={...};a.x=a[1];a.y=a[2];a.z=a[3];a.w=a[4];return a
end
vmath={vector3=v,vector4=v}
local nodes
local function box(_,x,y,ww,hh,color)
 local n={x=x,y=y,w=ww,h=hh,color=color,scale={1,1,1},uniforms={}}
 nodes[#nodes+1]=n;return n
end
local function shadow(self,x,y,ww,hh,alpha)
 local n=box(self,x,y,ww,hh,v(1,1,1,alpha));n.shadow=true;return n
end
local function tx(self,x,y,value,scale,color)
 nodes[#nodes+1]={text=value,x=x,y=y,font=scale,color=color}
end
gui={
 set_material=function(n,v)n.material=v end,
 set=function(n,k,v)n.uniforms[k]=v end,
 set_texture=function(n,v)n.texture=v end,
 play_flipbook=function(n,v)n.sprite=v end,
 set_scale=function(n,v)n.scale=v end,
 set_position=function(n,v)n.x=v[1];n.y=v[2] end,
 get_screen_position=function(n)return v(n.x,n.y,0)end,
}

local Shell=require "scripts.civic_shell_art"
local function near(a,b)return math.abs(a-b)<.00001 end
local function run(width,pane,enable)
 nodes={}
 local ui={civic=true,box=box,text=tx,shadow=shadow,
    colors={text=v(.91,.97,.97,1),muted=v(.65,.77,.80,1)},compact=function(str)return str end}
 local state={world=w,view="settlement",nodes={}}
 local old=Shell.eligible
 if not enable then Shell.eligible=function()return false end end
 Civic.draw(state,site,t,s,width*.5,272,pane,340,ui)
 Shell.eligible=old
 local homes,asset,reflect,swimmer={}
 local info={homes=homes}
 for _,n in ipairs(nodes)do
  if n.material=="civic_home" then homes[#homes+1]=n end
  if n.material=="chronicle_plate" and not info.plate then info.plate=n.uniforms.plate_view end
  if n.texture=="civic_shell_canopy" then
   assert(n.material=="civic_shell_contact" and n.uniforms.shell_frame[3]>0 and n.uniforms.shell_frame[4]>0)
   if n.uniforms.shell_mode[1]==0 then assert(not asset);asset=n else assert(not reflect);reflect=n end
  end
  if n.material=="civic_swimmer" then assert(not swimmer and n.sprite==body);swimmer=n end
 end
 assert(swimmer and #homes==#p.lots+1-(asset and 1 or 0))
 info.asset,info.reflect,info.swimmer=asset,reflect,swimmer
 return info
end
for _,width in ipairs({960,1200})do
 local pane=width==960 and 916 or 1148
 local before,after=run(width,pane,false),run(width,pane,true)
 local a,b=before.swimmer,after.swimmer
 for _,key in ipairs({"x","y","w","h","sprite","texture"})do assert(a[key]==b[key],"resident pose changed") end
 assert(a.scale[1]==b.scale[1])
 if mature then
  assert(not after.asset and not after.reflect and not Shell.eligible(p,s,"settlement",pane,340))
  assert(t.id=="settlement_1" and s.id=="civilization_1" and s.species_id=="filter_feeder"
      and body=="filter_a_risen" and #p.lots==expected[5] and after.plate and after.plate[2])
  -- Compare the actual GUI uniforms to the established plan, not a local
  -- building inventory: each of the three hulls and the one high lot must
  -- retain its original foundation, draw order and exact era-sized quad.
  local plan=require("scripts.settlement_close_art").story_sites(seed,site,expected[4],t.population)
  local span=math.min(pane*.64,340*1.36)
  local center=width*.5+p.side*pane*.017
  local seen,hub,i={},0,1
  assert(after.homes[i].uniforms.building[3]==-1)
  local sign=after.plate[2]>.5 and 1 or -1
  for row=1,2 do for _,q in ipairs(plan) do if q.row==row then
   i=i+1
   local n=assert(after.homes[i]);local l=n.uniforms.site_light;local g=n.uniforms.building
   local dx=(q.x-48)/96
   local footing=102+340*Shell.depth(q,p)
   local h=math.min(.425*340,span*(q.roof+q.h)*(row==1 and .0072 or .0092))
   assert(near(n.x,center+span*dx) and near(n.y,footing+.30*h)
       and near(n.w,span*q.w*(row==1 and .024 or .030)*(q.id==1 and 1.94 or 1.42))
       and near(n.h,1.40*h) and near(n.y-n.h*3/14,footing),"mature lot or contact moved")
   assert(near(g[1],((p.key+q.id*47)%113)/113) and near(g[2],q.h/(q.h+q.roof))
       and g[3]==1 and g[4]==(row==1 and 1 or 0))
   assert(l and l[1]==sign and l[2]==4+expected[4] and l[3]==q.hull
       and l[4]==(q.hub and 1 or 0),"mature shell uniform")
   seen[l[3]]=true;hub=hub+l[4]
  end end end
  assert(i==#after.homes and seen[0] and seen[1] and seen[2] and hub==1)
  -- Match the source-comparison resident pose, independently of the
  -- current swimmer_pose function (the material must not move an actor).
  local offset=seed==1865790641 and width==1200 and .24 or .32
  assert(near(b.x,width*.5+expected[6]*pane*offset) and near(b.y,162.86)
      and near(b.w,129.75407407407) and near(b.h,78.2) and b.scale[1]==-expected[6])
  print("VERIFIED MATURE WATER SHELLS",seed,w.meta.year,id,width,expected[4],body,#plan,hub,expected[3])
 elseif seed==69651375 then
  assert(after.asset and after.reflect and Shell.clear_front(p))
  for _,n in ipairs(after.homes)do if n.uniforms.building[3]==1 then
   local l=n.uniforms.site_light
   assert(l[2]==3 and l[3]==0 and l[4]==0,"early canopy companions obtained mature forms")
  end end
  local main
  for _,n in ipairs(before.homes)do
   if n.uniforms.building[3]>.5 and n.w>110 and (not main or n.w>main.w) then main=n end
  end
  local q,r=after.asset,after.reflect
  assert(main and near(main.x,q.x) and near(main.w,q.w) and near(q.h*512,q.w*249))
  local ground=q.y-q.h*.5+q.h*.022
  assert(near(ground,main.y-main.h*3/14) and near(ground,r.y+r.h*.5))
  assert((ground-102)/340<.29 and (ground-102+q.h*.36)/340<.40)
  local function matched(n)
   if n==main then return true end
   for _,m in ipairs(after.homes)do
    if n.x==m.x and n.y==m.y and n.w==m.w and n.h==m.h then return true end
   end
  end
  for _,n in ipairs(before.homes)do assert(matched(n),"another lot moved") end
  local kind=p.local_plate;p.local_plate=nil
  assert(not Shell.eligible(p,s,"settlement",pane,340));p.local_plate=kind
  assert(not Shell.eligible(p,s,"region",pane,340) and not Shell.eligible(p,s,"settlement",480,340))
  local era=s.technology.era;s.technology.era=1
  assert(not Shell.eligible(p,s,"settlement",pane,340));s.technology.era=era
  print("VERIFIED ONE WATER SHELL",seed,w.meta.year,id,width,body,q.w,q.h,ground,#p.lots)
 else
  assert(not after.asset and not after.reflect and not Shell.clear_front(p))
  for i,n in ipairs(before.homes)do local m=after.homes[i]
   assert(n.x==m.x and n.y==m.y and n.w==m.w and n.h==m.h)
   for key,val in pairs(n.uniforms)do for j=1,4 do assert(val[j]==m.uniforms[key][j]) end end
   if m.uniforms.building[3]==1 then
    assert(m.uniforms.site_light[1]==0 and m.uniforms.site_light[2]==0
        and m.uniforms.site_light[3]==0 and m.uniforms.site_light[4]==0,"early fallback obtained a mature material")
   end
  end
  print("VERIFIED FALLBACK",seed,w.meta.year,id,width,body,#p.lots)
 end
 assert(E.Save.boundary_stamp(w)==expected[3])
end
return w,turns
end
if arg and arg[1] then verify(assert(tonumber(arg[1])),assert(tonumber(arg[2])),arg[3]=="mature")
else
 local w,turns=verify(3874973,97)
 verify(3874973,97,true,w,turns)
 verify(69651375,80)
 verify(1865790641,58,true)
end
