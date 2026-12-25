-- Real globe and live town readout, with only GUI allocation mocked.
local function vector(x,y,z,w) return {x=x,y=y,z=z,w=w} end
local function nothing() end
vmath={vector3=vector,vector4=vector}
sys={get_config_int=function(k,d) return k=="eon.pixel_globe" and 1 or d end}
msg={post=nothing}
hash=function(k)return k end
package.loaded.socket={gettime=function()return 0 end}
local name_badge
gui=setmetatable({screen_to_local=function(_,p)return p end,new_box_node=function()return {}end,new_text_node=function(x,t)
 if t:match("^ПОСЕЛЕНИЕ ·") or t:match("^РЕГИОН %d+ ·") then name_badge=x end
 return {}
end},{__index=function()return nothing end})
local E=require "scripts.eon"
local S=require "scripts.world_slots"
local Scene=require "pixel.scene"
local Camera=require "pixel.approach"
local O=require "pixel.observations"
local world=assert(S.new_standard(87867631,true,true))
local rng=E.RNG.for_biosphere(world)
while world.meta.year<222 do E.Biosphere.season_step(world,rng);world.rng_states.biosphere=rng:get_state() end
local stamp=E.Save.boundary_stamp(world)
local place=assert(E.Civilization.region(world,59))
assert(place.population==60)
for _,width in ipairs({960,1200}) do
 local job={world=world,done=true,facts={yaw=math.pi/4,pitch=.34}}
 job.cam=Camera.new(job)
 local margin=width*.018
 local g={margin=margin,grid_width=.67*width,grid_height=370,planet_diameter=446,map_left=margin,
     map_bottom=94.5,map_near_top=491,map_near_bottom=65,map_end=margin+.67*width,layer_y=51}
 local a={box=function()return {}end,pie=nothing,modes=nothing}
 local h={world=world,view="map",selected_region=59,layer="biome",nodes={},pixel_job=job}
 name_badge=nil
 assert(Scene.draw(h,g,a))
 local x,y,visible=Scene.point(h,world.planet.map.regions[59])
 assert(visible and Scene.pick(h,{x=x,y=y})==59)
 assert(name_badge and name_badge.x>x+50)
 assert(Scene.pick(h,name_badge)==59,"readout points to a different region")
 local pin,tag
 for _,item in ipairs(h.pixel_paint.settlement_targets) do
  if item.id==59 then if item.r then pin=item else tag=item end end
 end
 assert(pin and tag and pin.x==x and pin.y==y)
 assert(Scene.pick(h,{x=tag.x+tag.w*.5-1,y=tag.y-tag.h*.5+1})==59)
 -- Just outside the drawn box the underlying geography is still clickable.
 local point={x=tag.x-tag.w*.5-2,y=tag.y}
 local p=h.pixel_paint
 local px,py=(point.x-p.x)/p.radius,(point.y-p.y)/p.radius
 assert(px*px+py*py<=1.01)
 local expected,dist
 for _,r in ipairs(world.planet.map.regions) do
  local sx,sy,z=O.project(world.planet.map,r,p.yaw,p.pitch)
  local d=(px-sx)^2+(py-sy)^2
  if z>0 and (not dist or d<dist) then expected,dist=r.id,d end
 end
 assert(expected and expected~=59 and Scene.pick(h,point)==expected)
 -- The ground-mode gesture is handled before orbit picking, even at the
 -- coordinates formerly occupied by the badge. No stale overlay hitbox.
 p.cam.mode="ground"
 assert(not Scene.pick(h,name_badge))
 assert(Scene.input(h,"touch",{pressed=true,screen_x=name_badge.x,screen_y=name_badge.y}))
 assert(Scene.input(h,nil,{screen_x=name_badge.x+8,screen_y=name_badge.y+3}))
 assert(p.cam.wantx~=0 and p.cam.wantz~=0)
 assert(Scene.input(h,"touch",{released=true,screen_x=name_badge.x,screen_y=name_badge.y}) and not p.cam.drag)
 h.view="tree"
 assert(not Scene.draw(h,g,a))
 assert(not Scene.pick(h,name_badge)) -- no prior view's clickable targets
end
assert(E.Save.boundary_stamp(world)==stamp)
print("Orbit settlement badge: confirmed projected hit zones in both widths; no stale targets or world mutation.")
