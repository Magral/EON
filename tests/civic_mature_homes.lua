-- Targeted source proof of ordinary settlement navigation. GUI operations are
-- recorded, not claimed as native frames, FPS or proof of the phone renderer.
local E=require "scripts.eon"
local W,T=require "scripts.world_slots",require "scripts.civilization_turn"
local C,H=require "scripts.civic_illustration",require "scripts.civic_mature_homes"
local Nav=require "scripts.ui_navigation"
local function v(x,y,z,w)return {x=x,y=y,z=z,w=w,x,y,z,w} end
vmath={vector3=v,vector4=v}
local nodes
local function box(_,x,y,w,h,color)
 local n={x=x,y=y,w=w,h=h,color=color,u={}}
 nodes[#nodes+1]=n;return n
end
local function screen(n)
 return v(n.x+(n.parent and n.parent.x or 0),n.y+(n.parent and n.parent.y or 0),0)
end
gui={CLIPPING_MODE_STENCIL=7,
 set_clipping_mode=function(n,m)assert(m==7);n.clip=true end,set_clipping_visible=function(n,b)assert(b==false);n.visible=b end,
 set_parent=function(n,p,f)assert(p.clip and f);n.parent=p;n.x=n.x-p.x;n.y=n.y-p.y end,
 set_position=function(n,p)n.x=p.x;n.y=p.y end,get_position=function(n)return v(n.x,n.y,0)end,get_screen_position=screen,
 set_material=function(n,k)n.mat=k end,set_texture=function(n,k)n.tex=k end,play_flipbook=function(n,k)n.frame=k end,
 set=function(n,k,p)n.u[k]=p end,set_scale=function(n,p)n.scale=p end}
local ui={box=box,shadow=function(o,x,y,w,h,a)local n=box(o,x,y,w,h,v(0,0,0,a));n.shadow=true;return n end,
 text=function()end,compact=function(s)return s end,civic=true,colors={text=v(1,1,1,1),muted=v(.6,.7,.8,1)}}
local function near(a,b)return math.abs(a-b)<.00001 end
local function review(w,id,expected)
 local stamp=E.Save.boundary_stamp(w)
 local site=w.planet.map.regions[id]
 local t,s=E.Civilization.region(w,id)
 local p=assert(C.profile(w,site,t,s))
 local state={world=w,world_index=1,view="civilization",nodes={}}
 assert(Nav.open_settlement(state,id) and state.view=="settlement")
 for _,width in ipairs({960,1200})do
  local sw=width-2*(math.max(14,.018*width)+5)
  local today=require("scripts.chronicle_everyday_issue").card(w,"town",t.id,id,sw)
  local bottom=102+(today and today.h+2 or 0);local h=442-bottom
  nodes={};C.draw(state,site,t,s,width*.5,(442+bottom)*.5,sw,h,ui)
  local grounds,buildings={},{}
  local clips,homes,shadows,people,details,variants=0,0,0,0,0,{}
  for _,n in ipairs(nodes)do
   if n.clip then clips=clips+1;assert(n.visible==false and near(n.w,sw) and near(n.h,h))end
   if n.mat=="civic_home" and n.u.building[3]==-4 then shadows=shadows+1 end
   if n.mat=="civic_painted_home" and n.u.home_grade.z==1 then
    assert(n.tex=="species_bank" and n.parent and n.parent.clip and #buildings==0)
    local ratios={slate=330/134,d_stones=330/118,steppe_clump=300/123,["basalt-slope"]=256/121}
    assert(ratios[n.frame] and near(n.w/n.h,ratios[n.frame]))
    grounds[#grounds+1]=n
   end
   if n.tex=="civic_mature_homes" then
    buildings[#buildings+1]=n
    homes=homes+1;assert(n.mat=="civic_painted_home" and n.parent and n.parent.clip and n.u.home_grade)
    local f=n.u.home_frame;local pt=screen(n)
    assert(near(f.x,pt.x) and near(f.y,pt.y) and near(f.z,n.w) and near(f.w,n.h))
    assert(pt.x-n.w/2>(width-sw)/2 and pt.x+n.w/2<(width+sw)/2 and pt.y-n.h/2>=bottom and pt.y+n.h/2<442)
    local pixelH=({mature_home_a=145,mature_home_b=137,mature_home_c=205})[n.frame]
    assert(pixelH and near(n.w*pixelH/256,n.h));variants[n.frame]=(variants[n.frame] or 0)+1
   end
   if n.frame=="grazer_upright" then
    if n.parent then people=people+1;assert(n.h>=10 and n.h<16)
    elseif expected then details=details+1;assert(n.h==30) end
   end
  end
  if expected then
   assert(#grounds>=2 and #grounds<=5)
   local plants,rocks=0,0
   for _,g in ipairs(grounds) do
    local a=screen(g)
    if g.frame=="steppe_clump" then plants=plants+1 else rocks=rocks+1 end
    for _,b in ipairs(buildings) do
     local z=screen(b)
     assert(math.abs(a.x-z.x)>=(g.w+b.w)*.5 or math.abs(a.y-z.y)>=(g.h+b.h)*.5)
    end
   end
   assert(plants>0 and rocks>0)
   if width==1200 then assert(plants==(id==29 and 2 or 1) and rocks==(id==29 and 3 or 2)) end
   assert(clips==1 and homes==#p.lots and shadows==homes and people==1 and details==1)
   local ids={};for _,q in ipairs(p.lots)do local f=H.form(q);ids[#ids+1]=f.id:sub(-1);assert(q.hub==(f.id=="mature_home_c"))end
   assert(table.concat(ids)==expected and variants.mature_home_c==1 and variants.mature_home_a and variants.mature_home_b)
   assert(H.eligible(p,s,"settlement",sw,h,w.meta.year))
   assert(not H.eligible(p,s,"region",sw,h,w.meta.year) and not H.eligible(p,s,"settlement",450,h,w.meta.year))
   local function neg(t,k,value) local prev=t[k];t[k]=value;assert(not H.eligible(p,s,"settlement",sw,h,w.meta.year));t[k]=prev end
   neg(p,"water",true);neg(p,"grazer_body_ratio",nil);neg(p,"biome","savanna");neg(s,"subsistence","general")
   neg(s.technology,"era",2);neg(s.technologies,4,nil);neg(s.science.discoveries,"engineering",nil)
   neg(s.science.discoveries,"engineering",w.meta.year+1)
  else assert(clips==0 and homes==0 and shadows==0 and #grounds==0) end
 end
 assert(Nav.close_settlement(state) and state.view=="civilization" and E.Save.boundary_stamp(w)==stamp)
 print("PASS ordinary current town, both widths",w.meta.seed,w.meta.year,id,expected or "early fallback",stamp)
end
-- No illustration of living cover without moisture and a nonzero biomass.
-- Unconfirmed/mismatched profiles do not reach the GUI.
local payload={biome="grassland",meadow_moisture=.4,meadow_relief=0,meadow_growth=0}
for _,k in ipairs({"meadow_moisture","meadow_growth","meadow_relief","biome"}) do
 local old=payload[k];payload[k]=nil
 H.margin({},payload,{},0,0,400,300,{},{});payload[k]=old
end
H.margin({},payload,{key=1},0,0,400,300,{}, {})
for _,c in ipairs({{20841071,627,29,75,"046d14b7","cbababaaa"},{1047290,414,93,70,"31065b6f","cbabab"}})do
 local w=assert(W.new_standard(c[1],true,true));local early,turns=nil,0
 repeat
  local r=assert(T.start(w)); turns=turns+1;assert(turns<=c[4])
  while r.phase=="seeking" do w,r=T.advance_detached(w,function()return true end);assert(w,r)end
  if r.choice_kind=="creator" then assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
  elseif r.choice_kind=="community" then w=assert(T.resolve_community(w,r.choice_id,"delegate",function()return true end))
  else assert(r.phase=="chapter" or r.phase=="limit" or r.phase=="quiet" or r.phase=="outcome",r.phase) end
  if not early then local t,s=E.Civilization.region(w,c[3]);if t and s and s.technology.era<2 then
   review(w,c[3]);early=true end end
 until w.meta.year>=c[2]
 assert(early and w.meta.year==c[2] and turns==c[4] and E.Save.boundary_stamp(w)==c[5]);review(w,c[3],c[6])
end
