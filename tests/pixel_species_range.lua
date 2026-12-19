local E=require "scripts.eon"
local O=require "scripts.observatory"
local Range=require "pixel.species_range"

local function pose(map,r,opposite)
 local yaw=((r.x-.5)/map.width-.5)*math.pi*2
 local pitch=(.5-(r.y-.5)/map.height)*math.pi
 return {x=333,y=268,radius=180,cam={zoom=1},yaw=yaw+(opposite and math.pi or 0),pitch=opposite and -pitch or pitch}
end
for _,case in ipairs({{87867631,222},{104729,118}}) do
 local w=E.WorldGen.generate(case[1])
 while w.meta.year<case[2] do
  if w.creator.pending then assert(E.Creator.choose(w,w.creator.pending.id,"observe"));E.Chronicle.collect(w) end
  local rng=E.RNG.for_biosphere(w);E.Biosphere.season_step(w,rng);w.rng_states.biosphere=rng:get_state()
 end
 local stamp=assert(E.Save.boundary_stamp(w))
 local living=0
 for _,s in ipairs(w.planet.biosphere.species) do
  local map=w.planet.map
  local home=O.species_home(w,s)
  if home then
   living=living+1
   local p=pose(map,home)
   local rows,total,badge,home_id=Range.visible(map,p,s)
   assert(badge and home_id==home.id and badge.region==home.id)
   local expected=0
   for _,amount in ipairs(s.populations) do if amount>0 then expected=expected+1 end end
   assert(total==expected and total>=#rows)
   for _,row in ipairs(rows) do
    assert(row.amount==s.populations[row.region] and row.diameter>0 and row.diameter<=13)
    assert(math.sqrt((row.x-p.x)^2+(row.y-p.y)^2)+row.diameter/2+1<=p.radius+.000001)
   end
   local opposite,other_count,other_badge,other_home=Range.visible(map,pose(map,home,true),s)
   assert(other_count==total and not other_badge and other_home==home_id)
   for _,row in ipairs(opposite) do assert(row.region~=home.id) end
  end
 end
 assert(living>=2 and stamp==E.Save.boundary_stamp(w))
 print("PASS natural selected-species ranges",case[1],case[2],living)
end
local map={width=4,height=1,regions={}}
for i=1,4 do map.regions[i]={id=i,x=i,y=1} end
local s={id="a",populations={.15,0,9,0}}
local p=pose(map,map.regions[1])
local rows,total,badge,home=Range.visible(map,p,s)
assert(total==2 and #rows==1 and rows[1].amount==.15 and not badge and home==3)
s.extinct=true;rows,total=Range.visible(map,p,s);assert(total==0 and #rows==0)
rows,total=Range.visible(map,p,nil);assert(total==0 and #rows==0)
s={id="b",populations={.1,0,.1,0}}
rows,total,badge,home=Range.visible(map,p,s)
assert(total==2 and badge and home==1)
print("PASS: tiny nonzero, hidden maximum, distinct selection, no species, extinct and stable ties")
