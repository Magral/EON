local E=require "scripts.eon"
local Art=require "scripts.chronicle_art"
local Dossier=require "scripts.archive_dossier_art"
local Slots=require "scripts.world_slots"

local first,second,duplicate=E.WorldGen.generate(1331161550),E.WorldGen.generate(1466206),E.WorldGen.generate(1331161550)
local old_load=Slots.load
Slots.load=function(slot) if slot==1 then return first end if slot==2 then return second end end
local previews={}
local before1,before2=assert(E.Save.boundary_stamp(first)),assert(E.Save.boundary_stamp(second))
local function region_with(world,expected)
    for _,r in ipairs(world.planet.map.regions) do
        if expected[r.biome] then return r.id,r.biome end
    end
    error("generated terrain missing")
end
local f,kind=region_with(first,{boreal_forest=true,temperate_forest=true,rainforest=true})
local o=region_with(second,{ocean=true})
local a,b=Slots.list(1,first,false,previews),Slots.list(2,second,false,previews)
Slots.load=old_load
local forest=assert(Dossier.selected_site(first,a[1],f))
local ocean=assert(Dossier.selected_site(second,b[2],o))
assert(forest==first.planet.map.regions[f] and ocean==second.planet.map.regions[o])
assert(forest.biome==kind and ocean.biome=="ocean")
assert(Art.habitat_profile(first,forest).biome==kind)
assert(Art.habitat_profile(second,ocean).biome=="ocean")
assert(not Dossier.selected_site(first,a[2],f))
assert(not Dossier.selected_site(second,a[1],o))
assert(not Dossier.selected_site(duplicate,a[1],f))
assert(not Dossier.selected_site(first,a[1],nil))
assert(not Dossier.selected_site(first,a[1],0))
assert(not Dossier.selected_site(first,a[1],1.5))
assert(not Dossier.selected_site(first,a[1],9999))
a[1].year=a[1].year+1
assert(not Dossier.selected_site(first,a[1],f))
assert(before1==E.Save.boundary_stamp(first) and before2==E.Save.boundary_stamp(second))
print("PASS archive dossier: active real forest/ocean, duplicate/inactive/stale/unknown rejected, world boundary unchanged")
