-- Exercise the ordinary current-town compositor with deterministic natural towns.
-- Mock only Defold drawing primitives: geometry/uniforms come from Civic.draw.
-- Capture mode allows comparison against the same source recipe before the edit.
local E=require'scripts.eon';local W=require'scripts.world_slots';local Civic=require'scripts.civic_illustration'
local old=arg[1]=='baseline'
local roofs=arg[1]=='roofs'
local emit=arg[2]=='capture'
local nodes={}
local function v(...)return {...}end
local function new(pos,size)
 local n={x=pos[1],y=pos[2],w=size[1],h=size[2],constants={}};nodes[#nodes+1]=n;return n
end
vmath={vector4=v,vector3=v}
gui={
 new_box_node=new,PIVOT_S='south',
 set_texture=function(n,t)n.texture=t end,
 play_flipbook=function(n,f)n.file=f end,
 set_material=function(n,t)n.material=t end,
 set=function(n,k,v)n.constants[k]=v end,
 set_scale=function(n,v)n.scale=v end,
 set_color=function(n,v)n.color=v end,
 set_pivot=function(n,v)n.pivot=v end,
 set_position=function(n,v)n.x,n.y=v[1],v[2] end,
 get_screen_position=function(n)return{x=n.x,y=n.y}end
}
local function box(_,x,y,w,h,c)local n=new(v(x,y),v(w,h));n.color=c;return n end
local function shadow(_,x,y,w,h,opacity)local n=box(nil,x,y,w,h,{1,1,1,opacity});n.shadow=true;return n end
local ui={box=box,shadow=shadow,text=function()end,colors={},civic=true}
local function fmt(t)return table.concat(t or {0,0,0,0},',')end
local function dump(id,w,h,stamp)
 if not emit then return end
 print('SCENE',id,w,h,stamp)
 for _,n in ipairs(nodes)do
  local m=n.material
  if m=='civic_home' then
   print('HOME',n.x,n.y,n.w,n.h,fmt(n.constants.building),fmt(n.constants.pigment),fmt(n.constants.site_light))
  elseif m=='chronicle_plate' then
   print('PLATE',n.x,n.y,n.w,n.h,fmt(n.constants.plate_view),fmt(n.constants.plate_land))
  elseif m=='alpine_backdrop' then
   print('ALPINE',n.x,n.y,n.w,n.h,fmt(n.constants.alpine_view),fmt(n.constants.alpine_land),fmt(n.constants.alpine_impact))
  elseif n.shadow then print('SHADOW',n.x,n.y,n.w,n.h,n.color[4])
  elseif n.file and n.texture then
   print('SPRITE',n.x,n.y,n.w,n.h,n.texture,n.file,fmt(n.color or {1,1,1,1}),n.scale and n.scale[1] or 1,n.pivot or 'center')
  elseif n.color then print('BOX',n.x,n.y,n.w,n.h,fmt(n.color)) end
 end
 print('END')
end
local scenarios={
 {3874973,130,101,'grassland',1},{3874973,130,97,'ocean',0},
 {3874973,160,93,'grassland',-1},{3874973,190,94,'temperate_forest',1},
 {3874973,210,93,'temperate_forest',-1},
 {1047290,250,125,'desert',-1},{1466206,150,74,'rainforest',1},
 {87867631,160,94,'alpine',0}
}
if arg[3]=='roof_subset' then
 scenarios={{3874973,130,101,'grassland',1},{3874973,130,97,'ocean',0},
     {1047290,250,125,'desert',-1}}
end
local world,last
local function ordinary(seed,year)
 if seed~=last then world=assert(W.new_standard(seed,true,true));last=seed end
 while world.meta.year<year do
  if world.creator.pending then assert(E.Creator.choose(world,world.creator.pending.id,'observe'));E.Chronicle.collect(world)end
  local rng=E.RNG.for_biosphere(world);E.Biosphere.season_step(world,rng);world.rng_states.biosphere=rng:get_state()
 end
 assert(world.meta.year==year);return world
end
for _,sc in ipairs(scenarios)do
 local seed,year,id,biome,light=unpack(sc)
 local w=ordinary(seed,year);local r=w.planet.map.regions[id]
 local town,society=E.Civilization.region(w,id)
 local profile=assert(Civic.profile(w,r,town,society));assert(r.biome==biome)
 local stamp=E.Save.boundary_stamp(w)
 for _,size in ipairs{{916,340,'settlement'},{1148,340,'settlement'},{300,142,'civilizations'}}do
  local sw,sh,view=unpack(size);nodes={}
  local self={world=w,view=view,nodes={}}
  Civic.draw(self,r,town,society,sw*.5,sh*.5,sw,sh,ui)
  local lots,sign,plate=0,0,nil
  for i,n in ipairs(nodes)do
   if n.material=='chronicle_plate' and not plate then plate=n.constants.plate_view end
   if n.material=='civic_home' and n.constants.building[3]>=0 then
    lots=lots+1
    local prev=assert(nodes[i-1]);assert(prev.shadow)
    local direction=prev.x-n.x
    local expected=old or light==0 and 1 or -light
    if old then expected=1 end
    assert(direction*expected>0 and math.abs(direction)<n.w*.21)
    local l=n.constants.site_light
    if not old then assert(l and l[1]==light)end
    if roofs then
     local form=profile.roof_form
     if biome=='grassland' then assert(form.code==1 and form.a==.96 and form.b==0)
     elseif biome=='desert' then assert(form.code==2 and form.a==.68 and form.b==.59)
     else assert(not form) end
     assert(l[2]==(form and form.code or 0) and l[3]==(form and form.a or 0)
         and l[4]==(form and form.b or 0))
    end
    sign=direction<0 and -1 or 1
   end
  end
  if light~=0 then assert(plate and ((plate[2]>.5 and 1 or -1)==light))end
  assert(lots==#profile.lots and E.Save.boundary_stamp(w)==stamp)
  print('PASS',seed,year,id,biome,sw,view,'light',light,'shadow',sign,'lots',lots,'stamp',stamp)
  if view=='settlement' and sw==916 then
   if roofs then
    print('ROOF RECORD',seed,year,id,biome,society.id,society.species_id,society.technology.era,town.population,profile.roof_form and profile.roof_form.code or 0)
   end
   dump(table.concat({seed,year,id,biome},'_'),sw,sh,stamp)
  end
 end
end
print(('PASS: %d natural slots, %d draw calls; lot layouts, current town identity and simulation stamps preserved.'):format(#scenarios,#scenarios*3))
