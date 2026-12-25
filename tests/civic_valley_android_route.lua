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

local V=require "scripts.civic_valley"
local Art=require "scripts.chronicle_art"
local Navigation=require "scripts.ui_navigation"
local DynamicTexture=require "visual_core.dynamic_texture"
local Map=require "scripts.planet_map"
-- Exact legacy-clock Android fixture: fresh world, first affordable Creator
-- option, no altered condition, ordinary registered settlement.
local world=assert(W.new_standard(87867631,false))
local rng=E.RNG.for_biosphere(world)
while world.meta.year<223 or world.planet.climate.season_index~=3 do
    local pending=world.creator.pending~=nil
    E.Biosphere.season_step(world,rng)
    world.rng_states.biosphere=rng:get_state()
    if not pending and world.creator.pending then
        local event=world.creator.pending
        local selected
        for _,option in ipairs(E.Creator.options(world)) do
            if option.cost==0 or world.creator.influence>=option.cost then selected=option;break end
        end
        assert(selected);assert(E.Creator.choose(world,event.id,selected.id));E.Chronicle.collect(world)
    end
    assert(world.meta.year<=223)
end
local region=world.planet.map.regions[59]
local town,society=E.Civilization.region(world,59)
assert(town.id=="settlement_7" and math.abs(town.population-62.463732997469)<1e-8)
assert(society.species_id=="spore_fern_s12" and world.planet.biosphere.living_species==26)
assert(region.biome=="temperate_forest" and region.biomass==1 and select(2,Map.landscape_impact(region))==0)
-- The exact screenshot is 1200x540 logical units, 2x framebuffer.
local width,height=1200,540
local margin=math.max(14,width*.018)+5
local sw=width-margin*2
local today=require("scripts.chronicle_everyday_issue").card(world,"town",town.id,59,sw)
assert(not today,"native screenshot had no everyday journal")
local sh=height-98-102
local p=assert(Civic.profile(world,region,town,society))
local profile=assert(V.profile(world,region,sw/sh,p.side,p.sun))
assert(profile.aspect==3.375)
local stamp=E.Save.boundary_stamp(world)
local self={world=world,world_index=1,view="map",nodes={},dynamic_textures={},android_probe=true}
assert(Navigation.open_settlement(self,59))
-- Load the production upload helper, rather than inventing a different
-- return convention for the texture adapter.
local f=assert(io.open("main/eon.gui_script","r"));local src=f:read("*a");f:close()
local first=assert(src:find("local function upload_texture",1,true))
local last=assert(src:find("-- Scoped illustrations",first,true))
local helper=src:sub(first,last-1)

local factory=assert(loadstring("local DynamicTexture=...\n"..helper.."\nreturn upload_texture"))
ui.upload=factory(DynamicTexture)
local accepted=false
local attempts,jobs=0,0
gui.new_texture=function(name,w,h,format,pixels,flip)
    assert(name==V.NAME and w==V.WIDTH and h==V.HEIGHT and format=="rgba" and flip)
    assert(type(pixels)=="string" and #pixels==w*h*4)
    attempts=attempts+1
    return accepted
end
gui.set_texture_data=function()error("ready revision must not upload again")end
local oldprint=print;local logs={}
print=function(...)
    local xs={...};for i=1,#xs do xs[i]=tostring(xs[i]) end
    logs[#logs+1]=table.concat(xs," ")
end
local function render()
    self.nodes={};nodes={}
    Civic.draw(self,region,town,society,sw/2,sh/2,sw,sh,ui)
end
local function contains(pattern)
    for _,line in ipairs(logs) do if line:find(pattern,1,true) then return true end end
end
render()
assert(self.civic_valley_target and self.civic_valley_target.profile.key==profile.key)
assert(contains("CIVIC VALLEY QUEUE") and not contains("CIVIC VALLEY READY"))
-- Real source painter and every resume. Native API is unavailable here;
-- intentionally fail the simulated upload first and verify fail-closed.
local function now()return os.clock()end
while not self.civic_valley_cache do
    V.tick(self,now);jobs=jobs+1;assert(jobs<2000)
end
assert(self.civic_valley_cache.pixels~=false and self.scene_dirty)
assert(contains("CIVIC VALLEY START") and contains("CIVIC VALLEY COMPLETE"))
render()
assert(attempts==1 and not contains("CIVIC VALLEY READY") and contains("result=false state_ready=false revision_match=false"))
accepted=true;render()
assert(attempts==2 and contains("CIVIC VALLEY READY") and contains("result=true state_ready=true revision_match=true"))
render();assert(attempts==2)
assert(E.Save.boundary_stamp(world)==stamp)
print=oldprint
-- Only the tests use an imitation upload. Do not copy its READY into native logs.
oldprint(("PASS source-only Android fixture (r59/223, pop %.3f, aspect %.4f, %d resumes, upload refusal and revision reuse checked)"):format(
 town.population,sw/sh,jobs))

-- Native c08b583 reached this registered r59 settlement at year 224,
-- population 63.725, current season 3 (next season index 4). Re-run its
-- ordinary source painter, then calibrate a model of checkpoint CPU cost
-- to the previous native 430-slice 3-ms run. No Android/FPS claim.
while world.meta.year<224 or world.planet.climate.season_index~=4 do
    local pending=world.creator.pending~=nil
    E.Biosphere.season_step(world,rng)
    world.rng_states.biosphere=rng:get_state()
    if not pending and world.creator.pending then
        local event=world.creator.pending
        for _,option in ipairs(E.Creator.options(world)) do
            if option.cost==0 or world.creator.influence>=option.cost then
                assert(E.Creator.choose(world,event.id,option.id));E.Chronicle.collect(world);break
            end
        end
    end
    assert(world.meta.year<=224)
end
region=world.planet.map.regions[59]
town,society=E.Civilization.region(world,59)
assert(math.abs(town.population-63.725487705609)<1e-8)
assert(world.planet.climate.current_season_index==3)
p=assert(Civic.profile(world,region,town,society))
profile=assert(V.profile(world,region,sw/sh,p.side,p.sun))
assert(profile.key=="v1:87867631:59:temperate_forest:3.375:0.6875:0.75:1:9:-1:0.3:0.21875:0.84")
stamp=E.Save.boundary_stamp(world)
local paint=V.paint
local unit={}
local start=os.clock()
local last=start
local reference=paint(profile,function()
    local t=os.clock();unit[#unit+1]=math.max(1e-6,t-last);last=t
end)
assert(#reference==786432 and #unit>430)
local source_cpu=os.clock()-start
local function model_slices(factor,budget)
    local slices,acc=1,0
    for _,dt in ipairs(unit) do
        acc=acc+dt*factor
        if acc>=budget then slices=slices+1;acc=0 end
    end
    return slices
end
-- The cost distribution is measured on local CPU. Scaling it to the
-- previous 430 native slices is only a calibrated conservative model,
-- not a trace of that emulator's checkpoints.
local lo,hi=0,64
assert(model_slices(hi,.003)>=430)
for i=1,40 do
    local m=(lo+hi)*.5
    if model_slices(m,.003)<430 then lo=m else hi=m end
end
local factor=hi
local model_old=model_slices(factor,.003)
local model_new=model_slices(factor,.012)
assert(model_old>=430 and model_old<470 and model_new<300)
local frame=356.083/384 -- exact failed API35 settlement cadence; 0.927s/slice
local virtual=0
local flag=false
sys={get_config_int=function(k,d)
    return k=="eon.android_valley_schedule_probe" and flag and 1 or d
end}
local function clk()return virtual end
local calls,units=0,0
V.paint=function(q,checkpoint)
    assert(q.key==profile.key);calls=calls+1
    return paint(q,function()
        units=units+1;assert(unit[units]);virtual=virtual+unit[units]*factor
        checkpoint()
    end)
end
local function work(android,paused)
    local s={world=world,world_index=1,view="settlement",settlement_region=59,android_probe=android,paused=paused}
    assert(not V.prepare(s,profile,function()error("partial upload")end))
    return s
end
local function run(s)
    local slices=0
    units=0;virtual=0
    repeat
        local before=virtual
        V.tick(s,clk)
        slices=slices+1
        assert(virtual-before<frame and slices<500)
        virtual=before+frame
    until s.civic_valley_cache
    assert(s.civic_valley_cache.pixels==reference and units==#unit and s.scene_dirty)
    assert(E.Save.boundary_stamp(world)==stamp)
    return slices
end
-- Non-probe and unpaused executions must not get the 12ms slice even
-- if a fixture flag was accidentally present; flags-off default is 3ms.
flag=false
local ordinary=run(work(true,true))
assert(ordinary==model_old or ordinary==model_old-1)
flag=true
local fast=work(true,true)
local diagnostic=run(fast)
assert(diagnostic==model_new or diagnostic==model_new-1)
assert(diagnostic*frame<300 and ordinary*frame>360)
assert(run(work(false,true))==ordinary)
assert(run(work(true,false))==ordinary)
-- Cancel during diagnostic generation; no stale target, mask or upload.
local stale=work(true,true);units=0;virtual=0
V.tick(stale,clk);assert(stale.civic_valley_job and not stale.civic_valley_cache)
stale.view="map";V.tick(stale,clk)
assert(not stale.civic_valley_job and not stale.civic_valley_cache and not stale.civic_valley_target)
-- The complete diagnostic image still enters the existing exact upload
-- and revision gate; no marker itself substitutes for the mask bytes.
self=fast;self.dynamic_textures={}
accepted=false;attempts=0;logs={}
print=function(...)
    local xs={...};for i=1,#xs do xs[i]=tostring(xs[i]) end
    logs[#logs+1]=table.concat(xs," ")
end
render()
assert(attempts==1 and not contains("CIVIC VALLEY READY") and contains("result=false state_ready=false revision_match=false"))
accepted=true;render()
assert(attempts==2 and contains("CIVIC VALLEY READY") and contains("result=true state_ready=true revision_match=true"))
render();assert(attempts==2 and #fast.civic_valley_cache.pixels==786432 and E.Save.boundary_stamp(world)==stamp)
print=oldprint
V.paint=paint
print(("PASS source-only r59/y224: %d checkpoints; local CPU %.3fs; model native-cadence %.3fs/slice, ordinary %d=%.1fs, diagnostic %d=%.1fs; exact 786432 RGBA bytes, same source owner/stamp %s"):format(
 #unit,source_cpu,frame,ordinary,ordinary*frame,diagnostic,diagnostic*frame,stamp))
