local E=require "scripts.eon"
local O=require "scripts.observatory"
local Art=require "scripts.chronicle_art"
local W=E.WorldGen.generate(1331161550)
local r1=assert(O.region_summary(W,1))
local info=assert(Art.habitat_profile(W,r1))
assert(info.region_id==1 and info.biome=="ocean")
local land,patch,uncertain
for _,r in ipairs(W.planet.map.regions) do
    if r.biome=="temperate_forest" or r.biome=="rainforest" then land=r;break end
end
assert(land)
patch=assert(Art.habitat_profile(W,O.region_summary(W,land.id)))
assert(patch.region_id==land.id and patch.biome==land.biome and patch.coast==nil)
assert(not Art.habitat_profile(W,{id=1,biome=land.biome}))
assert(not Art.habitat_profile(W,{id=999,biome="ocean"}))
assert(not Art.habitat_profile(W,nil))
-- Changing presentation inputs on a local copy varies the ocean, instead of
-- silently borrowing a coast or an ocean texture from another region.
local r=W.planet.map.regions[1]
r.neighbors={}
r.climate_mean_temperature=.22
info=assert(Art.habitat_profile(W,O.region_summary(W,1)))
assert(info.ice==1 and info.coast==nil)
r.climate_mean_temperature=.60
info=assert(Art.habitat_profile(W,O.region_summary(W,1)))
assert(info.ice==0 and info.coast==nil)
r.neighbors={land.id}
info=assert(Art.habitat_profile(W,O.region_summary(W,1)))
assert(info.coast and info.coast>0 and info.ice==0)
-- The neutral renderer has no atlas.
local labels={}
_G.vmath={vector4=function(...)return {...}end,vector3=function(...)return {...}end}
_G.gui={set_material=function(n,v)n.material=v end,set=function(n,k,v)n[k]=v end}
local ui={box=function()return {}end,text=function(_,_,_,s)labels[#labels+1]=s end,colors={}}
assert(Art.habitat({world=W},nil,0,0,300,177,ui,true)==false)
assert(labels[1]=="СРЕДА НЕ ПОДТВЕРЖДЕНА")
print(("EON HABITAT PROOF PASS: site %d/ocean, site %d/%s, real coast and ice, unknown biomes never borrowed"):format(r.id,land.id,land.biome))
