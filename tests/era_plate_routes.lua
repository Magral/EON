local E=require "scripts.eon"
local Art=require "scripts.chronicle_art"
_G.vmath={vector4=function(...)return {...} end}
_G.gui={set_material=function(n,v)n.material=v end,set=function(n,k,v)n[k]=v end}
local painted
local ui={box=function(_,x,y,w,h)painted={x=x,y=y,w=w,h=h};return painted end}
local function read(id,visible)
    Art.topic({},id,29,14,169,49,ui,visible)
    assert(painted.material=="chronicle_plate" and painted.plate_view[4]==6)
    assert(painted.plate_view[3]==169/49 and painted.plate_land[4]==(visible and 1 or .57))
    return painted.plate_view[1]
end
local seen={}
local function topic(id)
    local mark=read(id,true)
    assert(not seen[mark])
    assert(mark==read(id,false))
    seen[mark]=true
end
for _,id in ipairs({"biosphere","reason","society","technosphere"}) do topic(id) end
for _,era in ipairs(E.Technology.eras()) do topic(era.id) end
topic("science_unlocated")
assert(read("unknown",false)==read("science_unlocated",false))
local w=E.WorldGen.generate(104729)
assert(w.civilization.living_societies==0)
assert(not Art.science_site(w,{id="civilization_1"}))
local a,b,c={civilization_id="civilization_1",region_id=2,population=63},
    {civilization_id="civilization_1",region_id=1,population=63},
    {civilization_id="civilization_2",region_id=7,population=90}
local invalid={civilization_id="civilization_1",region_id=999,population=100}
w.civilization.settlements={a,b,c,invalid}
local site,town=Art.science_site(w,{id="civilization_1"})
assert(site==w.planet.map.regions[1] and town==b) -- real region + same owner; stable tie
b.population=0
site,town=Art.science_site(w,{id="civilization_1"})
assert(site==w.planet.map.regions[2] and town==a)
a.population=0
assert(not Art.science_site(w,{id="civilization_1"})) -- another town must not replace it
assert(w.civilization.settlements[4]==invalid and invalid.population==100)
print("PASS: nine distinct era marks, neutral unavailable symbol; world/society ownership and live site checks")
