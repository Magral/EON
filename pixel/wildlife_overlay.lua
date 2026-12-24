-- Sparse read-only examples of documented wild populations. The full range
-- of any selected taxon remains exclusively in the Species layer.
local O=require "pixel.observations"
local Fauna=require "hybrid.story_fauna"
local M={}
local ROLES={"herbivore","producer","predator","omnivore"}
local PALETTE={herbivore={.34,.62,.88},producer={.28,.72,.43},predator={.96,.26,.18},omnivore={.98,.78,.36}}
local function rgb(c,a)return vmath.vector4(c[1],c[2],c[3],a or 1)end
local function overlaps(x,y,r,t)
 if t.h then
  local dx=math.max(0,math.abs(x-t.x)-t.w*.5)
  local dy=math.max(0,math.abs(y-t.y)-t.h*.5)
  return dx*dx+dy*dy<(r+5)^2
 end
 return (x-t.x)^2+(y-t.y)^2<(r+(t.r or 0)+7)^2
end
function M.examples(w,g,paint,towns,selected)
 local blocked={}
 for _,t in ipairs(towns)do blocked[t.region_id]=true end
 local by_role={}
 for _,role in ipairs(ROLES)do by_role[role]={} end
 local species={}
 for _,s in ipairs(w.planet.biosphere.species or {})do
  if not s.extinct and by_role[s.role] and Fauna.shape(s,w.meta.seed) then
   species[#species+1]=s
  end
 end
 local rad=(g.width or 960)>=1100 and 20 or 18
 local left,right=g.margin+70,g.map_end-10
 local bottom,top=g.layer_y+32,g.map_near_top-6
 local map=w.planet.map
 local selection
 if selected then
  local sx,sy,sz=O.project(map,selected,paint.yaw,paint.pitch)
  if sz>.055 then selection={x=paint.x+sx*paint.radius,y=paint.y+sy*paint.radius,r=8} end
 end
 for _,region in ipairs(map.regions)do
  if not blocked[region.id] then
   local dx,dy,z=O.project(map,region,paint.yaw,paint.pitch)
   local x,y=paint.x+dx*paint.radius,paint.y+dy*paint.radius
   local clearance=paint.radius*(1-math.sqrt(dx*dx+dy*dy))
   local fits=z>.20 and clearance>=rad+4 and x-rad>=left and x+rad<=right and y-rad>=bottom and y+rad<=top
   if fits and selection and selected.id~=region.id and overlaps(x,y,rad,selection) then fits=false end
   if fits then
    for _,q in ipairs(paint.settlement_targets or {})do if overlaps(x,y,rad,q)then fits=false;break end end
   end
   if fits then
    local best={}
    for _,s in ipairs(species)do
     local n=(s.populations or {})[region.id]
     if type(n)=="number" and n>.5 and n<math.huge then
      local a=best[s.role]
      if not a or n>a.amount or n==a.amount and s.id<a.species.id then
       best[s.role]={region=region.id,x=x,y=y,r=rad,amount=n,species=s,role=s.role,selected=selected and selected.id==region.id}
      end
     end
    end
    for role,mark in pairs(best)do by_role[role][#by_role[role]+1]=mark end
   end
  end
 end
 for _,rank in pairs(by_role)do
  table.sort(rank,function(a,b)
   return a.amount>b.amount or a.amount==b.amount and a.region<b.region
  end)
 end
 local marks,used_regions,used_species={}, {}, {}
 local cap=(g.width or 960)>=1100 and 4 or 3
 local function place(rank)
  for _,mark in ipairs(rank)do
   if not used_regions[mark.region] and not used_species[mark.species.id] then
    local clear=true
    for _,old in ipairs(marks)do
     if overlaps(mark.x,mark.y,mark.r+8,old)then clear=false;break end
    end
    if clear then
     marks[#marks+1]=mark;used_regions[mark.region]=true;used_species[mark.species.id]=true
     return
    end
   end
  end
 end
 -- Real diversity before adding another example of the same role. The
 -- amount is a selection aid, never a hidden "global maximum" assertion.
 for _=1,2 do
  for _,role in ipairs(ROLES)do
   if #marks>=cap then return marks end
   place(by_role[role])
  end
 end
 return marks
end
function M.draw(self,g,a,paint,towns,selected)
 if not a.portrait then return 0 end
 local marks=M.examples(self.world,g,paint,towns,selected)
 paint.wildlife_targets={}
 paint.wildlife_marks=marks
 for _,m in ipairs(marks)do
  local r=m.r
  local ink=rgb(m.selected and {1,.78,.36} or PALETTE[m.role],.96)
  a.pie(self,m.x,m.y,2*r+3,2*r+3,rgb({.025,.055,.076},.94))
  a.pie(self,m.x,m.y,2*r-1,2*r-1,rgb({.041,.103,.119},.98))
  local ring=a.pie(self,m.x,m.y,2*r+1,2*r+1,ink)
  gui.set_inner_radius(ring,r-1.6)
  a.portrait(self,m.species,m.x,m.y,r*1.72,true,nil,{portrait=true,max_width=r*1.66})
  paint.wildlife_targets[#paint.wildlife_targets+1]={id=m.region,x=m.x,y=m.y,r=r+1.5}
 end
 return #marks
end
return M
