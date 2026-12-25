-- Test the production queue and node assignments without native GPU calls.
-- The renderer's exact signature is real; pixel generation is a bounded fake.
local E=require "scripts.eon"
local P=require "scripts.planet_map"
local I=require "scripts.procedural_identity"
local f=assert(io.open("main/eon.gui_script"));local body=f:read("*a");f:close()
local i=assert(body:find("local ARCHIVE_PORTRAIT_SIZE",1,true))
local j=assert(body:find("local function draw_outcome",i,true))
local A=require "scripts.archive_hemisphere"
local calls,fail={},false
local real_raster=A.raster
local poses={}
A.raster=function(seed,snapshot,size,checkpoint,pose)
    for row=1,size do checkpoint() end
    local yaw=seed%31+snapshot.planet.map.regions[1].moisture
    local pitch=.34
    if pose then assert(size==160 and pose.yaw==yaw and pose.pitch==pitch);poses[#poses+1]=seed end
    return seed..":"..size..":"..tostring(snapshot.planet.map.regions[1].moisture),yaw,pitch
end
local tick_clock=0
local last_node
local function node(_,x,y,w,h,t)
    last_node={x=x,y=y,w=w,h=h,t=t,visible=true};return last_node
end
local env=setmetatable({
    PlanetMap=setmetatable({rasterize=function(regions,colors,seed,w,h,ocean,biome_layer,grid,clouds,geo,band,checkpoint)
        for row=1,h do checkpoint(row,h) end
        return seed..":"..w..":"..P.surface_signature(regions,colors,ocean,true)
    end},{__index=P}),ProceduralIdentity=I,
    socket={gettime=function()tick_clock=tick_clock+.00005;return tick_clock end},
    vmath={vector4=function(...)return {...}end},COLORS={text={}},add_pie=node,add_box=node,
    add_text=function(_,x,y,value)return {x=x,y=y,text=value,visible=true}end,
    gui={set_texture=function(n,t)n.texture=t end,set_enabled=function(n,v)n.visible=v end,set_text=function(n,t)n.text=t end},
    upload_texture=function(s,name,w,h,pixels,key)
        assert(w==h and type(pixels)=="string" and #key>0)
        calls[#calls+1]={name=name,size=w,key=key,pixels=pixels}
        if fail and name:match("quick") then return false end
        return true
    end,
    release_texture=function(s,name)calls[#calls+1]={release=name}end}, {__index=_G})
local draw,tick=setfenv(assert(loadstring(body:sub(i,j-1).."\nreturn draw_world_preview,advance_archive_portrait")),env)()
local function entry(w)return {seed=w.meta.seed,year=w.meta.year,preview={regions=w.planet.map.regions,profile=w.planet.profile,
    portrait_source="world_current_map",portrait_year=w.meta.year}}end
local a,b=E.WorldGen.generate(1466206),E.WorldGen.generate(77)
local e1,e2=entry(a),entry(b)
local initial1,initial2=E.Save.boundary_stamp(a),E.Save.boundary_stamp(b)
local s={world=a,world_slots={e1,e2}}
local function run_until(predicate)
    for _=1,200 do if predicate() then return end;tick(s) end
    error("queue did not settle")
end
local function drained()return not s.archive_portrait_job and (not s.archive_portrait_targets or not next(s.archive_portrait_targets))end
draw(s,e1,1,100,100,130);draw(s,e2,2,260,100,130)
local t1,t2=s.archive_portrait_targets[1],s.archive_portrait_targets[2]
-- An open dossier while both cards are still cold shares one exact
-- pending card; it must switch off the temporary texture before release.
draw(s,e2,4,500,130,174,2)
assert(not s.archive_portrait_targets[4] and not t1.companion)
local detail=assert(t2.companion)
assert(detail.node==last_node and not detail.node.visible and detail.placeholder.visible)
assert(t1.regions~=e1.preview.regions and t2.regions~=e2.preview.regions)
assert(t1.node.visible==false and t2.node.visible==false)
run_until(function()return s.archive_quick_textures[1] and s.archive_quick_textures[2] end)
assert(#calls==2 and calls[1].name=="eon_archive_quick_1" and calls[2].name=="eon_archive_quick_2")
assert(calls[1].size==64 and calls[2].size==64 and t1.node.texture==calls[1].name and t2.node.texture==calls[2].name)
assert(detail.node.texture=="eon_archive_quick_2" and detail.node.visible and not detail.placeholder.visible)
assert(t1.loading.text=="ДЕТАЛИЗАЦИЯ" and t1.node.visible and not t1.placeholder.visible)
run_until(drained)
assert(s.archive_textures[1]==t1.key and s.archive_textures[2]==t2.key)
assert(t1.node.texture=="eon_archive_surface_1" and t2.node.texture=="eon_archive_surface_2")
assert(not t1.loading.visible and not t2.loading.visible and not next(s.archive_quick_textures))
assert(calls[3].size==160 and calls[4].release=="eon_archive_quick_1" and calls[5].size==160 and calls[6].release=="eon_archive_quick_2")
assert(detail.node.texture=="eon_archive_surface_2" and detail.node.visible and not s.archive_textures[4])
assert(#poses==2 and poses[1]==1466206 and poses[2]==77)
-- Focus 2 -> 1 with a populated card. The enlarged selection must
-- already show the correct 160px surface on its very first draw.
local before=#calls
for _,width in ipairs({960,1200}) do
    for _,slot in ipairs({2,1,2}) do
        draw(s,s.world_slots[slot],4,width*.75,240,173,slot)
        assert(last_node.visible and last_node.texture=="eon_archive_surface_"..slot and last_node.w==173)
        assert(drained() and #calls==before)
    end
end
-- Deliberately linking to a different slot cannot expose its texture.
draw(s,e1,4,500,130,174,2)
assert(not last_node.visible and s.archive_portrait_targets[4].dossier==e1)
s.archive_portrait_targets=nil
-- Opening the same world is free; same seed/year with a differently
-- witnessed regional climate must cancel the old pending texture.
s.archive_portrait_targets=nil;local old=#calls
draw(s,e1,1,100,100,130);draw(s,e2,2,260,100,130);assert(drained() and #calls==old)
local r=e1.preview.regions[1];local old_moisture=r.climate_mean_moisture
r.climate_mean_moisture=old_moisture>.90 and old_moisture-.03 or old_moisture+.01
draw(s,e1,1,100,100,130);local stale=s.archive_portrait_targets[1];tick(s);assert(s.archive_portrait_job.quick)
draw(s,e1,4,500,130,174,1)
local obsolete=assert(stale.companion);assert(not obsolete.node.visible and not s.archive_portrait_targets[4])
r.climate_mean_moisture=r.climate_mean_moisture+.01
s.archive_portrait_targets=nil;draw(s,e1,1,100,100,130);local new=s.archive_portrait_targets[1]
draw(s,e1,4,500,130,174,1)
assert(new.companion and not new.companion.node.visible and new.companion~=obsolete)
assert(stale.key~=new.key and new.node.visible==false and stale.regions[1].moisture~=new.regions[1].moisture)
assert(not new.pose)
run_until(drained);assert(s.archive_textures[1]==new.key)
assert(not obsolete.node.visible and new.companion.node.visible and new.companion.node.texture=="eon_archive_surface_1")
for i=old+1,#calls do assert(calls[i].key~=stale.key) end
-- A failed low-resolution upload must not loop forever or block full art.
fail=true;r.climate_mean_moisture=r.climate_mean_moisture+.01;draw(s,e1,1,100,100,130);local fallback=s.archive_portrait_targets[1]
run_until(drained);assert(s.archive_textures[1]==fallback.key and fallback.node.visible and not fallback.loading.visible)
assert(not fallback.pose and #poses==3)
-- Outcome still follows its independent previous-world path and 288px queue.
fail=false;s.archive_portrait_targets=nil;local n=#calls;draw(s,e2,0,100,100,130);run_until(drained)
assert(#calls==n+1 and calls[#calls].size==288 and calls[#calls].name=="eon_archive_surface_0")
-- Controlled test changed one input above; untouched second world stays exact.
r.climate_mean_moisture=old_moisture
-- Unsupported historic record has no borrowed texture, even with cached slot.
local wrong=entry(b);wrong.preview.portrait_source="historical_record"
draw(s,wrong,2,260,100,130)
assert(not s.archive_portrait_targets[2] and last_node.texture==nil)
A.raster=real_raster
assert(initial2==E.Save.boundary_stamp(b) and initial1==E.Save.boundary_stamp(a))
print("PASS archive progressive: both quick previews first, sharp replace/release, exact snapshot cancellation, cached reopen, quick failure fallback, outcome independent")

print("PASS archive focus: cached 2->1 immediate in both widths, cold quick/full shared, wrong slot and stale snapshot rejected; no extra upload")
