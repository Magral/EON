-- Tile streaming may replace geometry, never the active camera or snapshot.
local now, jobs, uploads, bakes=0,{},{},{}
package.loaded["socket"]={gettime=function()now=now+.001;return now end}
package.loaded["pixel.surface_climate"]={snapshot=function(w,seasonal)assert(not seasonal);return {home=w}end}
package.loaded["pixel.approach"]={new=function(job)
    return {job=job, yaw=job.facts.yaw,pitch=job.facts.pitch,zoom=1,blend=0,mode="orbit"}
end}
local fail_detail=false
local fail_upload=false
package.loaded["pixel.tiles"]={generate=function(seed,snapshot,quick,previous,legacy)
    jobs[#jobs+1]={seed=seed,home=snapshot.home,quick=quick,previous=previous,legacy=legacy}
    if not quick and (fail_detail=="all" or (fail_detail=="coast" and not legacy)) then error("detail unavailable") end
    return {quick=quick,legacy=legacy}, {tile_count=quick and 9600 or 86400,yaw=.4,pitch=.2}
end}
sys={get_config_int=function()return 1 end}
hash=function(x)return x end
resource={set_buffer=function(_,data)
    if fail_upload and not data.quick and not data.legacy then error("coastal upload unavailable") end
    uploads[#uploads+1]=data
end}
msg={post=function(_,_,p)bakes[#bakes+1]=p end}
local P=require "pixel.scene"
local world={meta={seed=123,year=170}}
local s={world=world,view="map",layer="biome",selected_region=45}
assert(not P.draw(s,{},{}))
P.tick(s,0)
local c=s.pixel_job.cam
assert(c and not s.pixel_job.done and #uploads==1 and uploads[1].quick and #bakes==1 and not bakes[1].trace)
local before=s.pixel_job.facts
c.yaw,c.pitch,c.zoom=1.2,-.33,1.14
P.tick(s,0)
assert(s.pixel_job.cam==c and s.pixel_job.done and #uploads==2 and #bakes==2 and bakes[2].trace
    and jobs[1].home==world and jobs[2].home==world and jobs[2].previous==before)
assert(bakes[2].yaw==1.2 and bakes[2].pitch==-.33 and bakes[2].zoom==1.14 and s.selected_region==45)
local updated={meta={seed=123,year=171}}
s.world=updated
assert(not P.draw(s,{},{}));P.tick(s,0)
assert(s.pixel_job.done and #uploads==3 and not uploads[3].quick and jobs[3].home==updated)
s.world={meta={seed=999,year=1}}
assert(not P.draw(s,{},{}));P.tick(s,0)
assert(#uploads==4 and uploads[4].quick and s.pixel_job.cam~=c)
fail_detail="all";P.tick(s,0)
assert(s.pixel_job.cam and s.pixel_job.legacy and not s.pixel_job.done and #uploads==4)
P.tick(s,0)
assert(s.pixel_job.cam and s.pixel_job.done and not s.pixel_job.failed and #uploads==4)
for i,failure in ipairs({"compute","upload"}) do
    s.world={meta={seed=1000+i,year=170}}
    fail_detail=false;fail_upload=false
    assert(not P.draw(s,{},{}));P.tick(s,0)
    local cam=s.pixel_job.cam
    local before=#uploads
    assert(cam and s.pixel_job.facts.tile_count==9600)
    fail_detail=failure=="compute" and "coast"
    fail_upload=failure=="upload"
    P.tick(s,0)
    assert(s.pixel_job.legacy and s.pixel_job.cam==cam and #uploads==before)
    P.tick(s,0)
    assert(s.pixel_job.done and s.pixel_job.cam==cam and #uploads==before+1 and uploads[#uploads].legacy)
end
print("PASS: preview/camera invariant and single legacy detail retry after generation or upload failure")
