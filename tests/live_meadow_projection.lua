-- A native gallery/card is only a second view of a live place. Derive
-- parameters and roots from that place, not from panel width or actor.
local E=require "scripts.eon"
local A=require "scripts.chronicle_art"
local w=E.WorldGen.generate(1047290)
local map=w.planet.map
vmath={vector4=function(...)return {...}end,vector3=function(...)return {...}end}
gui={set_material=function()end,set=function(n,k,v)n[k]=v end,
 set_texture=function()end,play_flipbook=function(n,k)n.asset=k end,set_scale=function()end}
local function read(id,width,height)
 local nodes={}
 local function box(s,x,y,ww,hh)
  local n={x=x,y=y,w=ww,h=hh}
  nodes[#nodes+1]=n;return n
 end
 local r=map.regions[id]
 assert(r.biome=="grassland")
 assert(A.habitat({world=w},r,0,0,width,height,
  {box=box,local_climate=true,meadow_bank=true},false))
 return nodes
end
local small,wide=read(56,332,173),read(56,1155,300)
assert(small[1].plate_view[4]<=-2 and small[1].plate_view[3]~=wide[1].plate_view[3])
for _,i in ipairs({1,2,4})do assert(small[1].plate_view[i]==wide[1].plate_view[i]) end
for i=1,4 do assert(small[1].plate_land[i]==wide[1].plate_land[i]) end
local crop={}
for i=2,#wide do local a=wide[i];crop[("%.5f"):format(a.x/300)]=a.asset end
for i=2,#small do local a=small[i];assert(crop[("%.5f"):format(a.x/173)]==a.asset) end
assert(#wide>#small and #small>=2)
local other=read(22,332,173)
assert(other[1].plate_view[4]~=small[1].plate_view[4]) -- neighbouring elevations
local r=map.regions[56]
local old=r.biomass;r.biomass=0
local barren=read(56,1155,300)
assert(barren[1].plate_land[4]==0)
for i=2,#barren do assert(barren[i].asset~="a_grasses") end
r.biomass=old
assert(A.habitat_profile(w,r).meadow_moisture==nil)
print("Live meadow: site + sun + ridge camera stable in both aspect ratios; lower relief differs; barren has no tuft.")
