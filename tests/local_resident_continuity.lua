-- Two actual standard turns: the new likeness is keyed by the recorded
-- split and founding family, not a seed, narrator choice, or tool age.
local E=require "scripts.eon"
local Slots=require "scripts.world_slots"
local T=require "scripts.civilization_turn"
local F=require "scripts.figures_reader"
local Epoch=require "scripts.figure_epoch_style"
local G=require "scripts.figure_epoch_gallery"
local P=require "hybrid.figure_portrait"
local Fauna=require "hybrid.story_fauna"
local function yes() return true end
local function run(seed,last,observe)
    local w=assert(Slots.new_standard(seed,true,true))
    local r=assert(T.start(w))
    while w.meta.year<last do
        if r.phase=="seeking" then w,r=T.advance_detached(w,yes);assert(w,r)
        else
            if r.phase=="choice" and r.choice_kind=="creator" then
                assert(E.Creator.choose(w,r.choice_id,"observe"));E.Chronicle.collect(w)
            elseif r.phase=="choice" and r.choice_kind=="community" then
                local q=assert(T.community_quote(w));w=assert(T.resolve_community(w,q.id,"delegate",yes))
            else assert(r.phase=="chapter" or r.phase=="quiet") end
            r=assert(T.start(w))
        end
        if observe then observe(w) end
    end
    return w
end
local function find(rows,id)
    for _,r in ipairs(rows) do if r.id==id then return r end end
end
local C=require "scripts.civic_illustration"
local Art=require "scripts.chronicle_art"
-- Record actual atlas/flipbook requests; no GPU, image or device claim.
local function vector(x,y,z,w) return {x=x,y=y,z=z,w=w} end
vmath={vector3=vector,vector4=vector}
local seen={}
gui={set_texture=function(n,t) n.tex=t end,play_flipbook=function(n,k) seen[#seen+1]={n.tex,k} end,
 set_material=function() end,set=function() end,set_scale=function() end,set_position=function(n,v) n.pos=v end,
 get_screen_position=function(n)return n.pos end}
local function box(_,x,y) return {pos=vector(x,y)} end
local ui={box=box,text=function() end,colors={},shadow=function() end}
local old_habitat=Art.habitat
Art.habitat=function() end -- Only the unrelated ground painting is excluded.
local catalog={filter_a_risen="figure_filter_risen",filter_branch_upright="figure_filter_risen",fern_branch_walker="figure_fern_branch"}
local inspected,history=0,0
for _,case in ipairs{{102606106,175,{69}},{69651375,217,{50,80}},{1865790641,119,{58}},{3874973,195,{97}},{35230650,257,{78}}} do
 local w=run(case[1],case[2])
 local mark=E.Save.boundary_stamp(w)
 for _,rid in ipairs(case[3]) do
  local r=w.planet.map.regions[rid]
  local t,s=E.Civilization.region(w,rid)
  local sp=assert(find(w.planet.biosphere.species,s.species_id))
  local l=assert(find(w.civilization.figures.lines,"lineage."..s.id))
  local person=l.people[1]
  local wild,_,_,_,plan=Fauna.shape(sp,w.meta.seed)
  local body=P.reconstructed_body(l,person)
  assert(not plan and catalog[body] and l.portrait_base.f==wild and l.founding.settlement_id==t.id
    and l.founding.region_id==rid and s.origin_year==l.founding.year)
  local got,ratio,found=C.local_resident_plate(w,r,t,s,sp)
  assert(got==body and ratio>0 and found==s.origin_year and P.describe(l,person).file==body)
  local function card()
   seen={};C.paint_local_plate({},got,0,0,ratio*70,70,box)
   assert(#seen==1 and seen[1][1]==catalog[body] and seen[1][2]==body)
  end
  card()
  local function check_poses(expected)
   local f=assert(C.profile(w,r,t,s))
   assert(f.local_plate==expected)
   if r.biome=="ocean" then
    if not expected then assert(not f.swimmer_ratio) end
   else
    local actors,form=C.resident_poses(f,w.meta.seed,t.population,-110,110,0,916,0,340,462)
    assert(#actors==(expected and 1 or 0) and form==expected)
   end
  end
  check_poses(body)
  for _,width in ipairs{916,1148} do
   seen={};C.draw({world=w,view="settlement",nodes={}},r,t,s,0,0,width,340,ui)
   assert(#seen==1 and seen[1][1]==catalog[body] and seen[1][2]==body,table.concat({w.meta.seed,rid,width,#seen,body},":"))
  end
  local role=sp.role
  local function reject(obj,k,v)
   local old=obj[k];obj[k]=v
   assert(not C.local_resident_plate(w,r,t,s,sp),k)
   check_poses(nil)
   obj[k]=old
  end
  reject(l.portrait_base,"body",nil)
  reject(person.portrait,"k",nil)
  reject(person.portrait,"k",person.portrait.k+1)
  reject(l.portrait_base,"s","wrong_taxon")
  reject(l.founding,"region_id",rid+1)
  reject(l.founding,"settlement_id","foreign")
  reject(l.portrait_base,"f","burrow")
  reject(l,"untraced",w.meta.year)
  if l.portrait_base.split then reject(l.portrait_base,"split",l.portrait_base.split+1) end
  if l.portrait_base.parent_split then reject(l.portrait_base,"parent_split",nil) end
  assert(not C.local_resident_plate(w,r,t,s,find(w.planet.biosphere.species,"burrower")))
  for _,town in ipairs(w.civilization.settlements) do
   if town~=t and town.civilization_id==s.id then
    assert(not C.local_resident_plate(w,w.planet.map.regions[town.region_id],town,s,sp))
   end
  end
  if r.biome=="ocean" then
   local temp=r.climate_mean_temperature;r.climate_mean_temperature=.10
   assert(C.local_resident_plate(w,r,t,s,sp)==body and not C.profile(w,r,t,s).swimmer_ratio)
   r.climate_mean_temperature=temp
  end
  local scenes=0
  for i,q in ipairs(l.people) do
   local view=F.select(w,1,1)
   for j,cur in ipairs(w.civilization.figures.lines) do if cur==l then view=F.select(w,j,i);break end end
   local remembered=G.rows({world=w,world_index=1},view)
   for _,row in ipairs(remembered or {}) do
    if row.outfit and P.civic_image(l,q,row.outfit) then
     assert(row.year>=q.adult_year and (not q.death_year or row.year<=q.death_year)
      and P.reconstructed_body(l,q)==body)
     scenes=scenes+1
    end
   end
  end
  history=history+scenes; inspected=inspected+1
  assert(E.Save.boundary_stamp(w)==mark)
  print("LOCAL PLATE OK",w.meta.seed,w.meta.year,l.founding.year,rid,sp.id,wild,body,scenes)
 end
end
Art.habitat=old_habitat
assert(inspected==6 and history>0)
print("CROSS-SURFACE PASS",inspected,history)
