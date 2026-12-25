-- Bounded foreground worker and locality gating. No native performance claim.
local V=require "scripts.civic_valley"
local function site(id,biome,e,x,y)
 return {id=id,biome=biome,elevation=e,moisture=.67,biomass=.85,x=x,y=y,
    neighbors={},disturbance=0}
end
local center=site(5,"temperate_forest",.60,2,2)
local west=site(4,"temperate_forest",.37,1,2)
local east=site(6,"alpine",.78,3,2)
center.neighbors={4,6}
local world={meta={seed=101},planet={climate={insolation=.72},
    map={width=3,regions={[4]=west,[5]=center,[6]=east}}}}
local p=assert(V.profile(world,center,2.7,-1,.37))
assert(p.channel<.5 and p.rise>0)
assert(not V.profile(world,site(5,"temperate_forest",.60,2,2),2.7,-1,.37))
assert(not V.profile(world,center,1,-1,.37))
local previous=center.biome;center.biome="grassland"
assert(not V.profile(world,center,2.7,-1,.37));center.biome=previous
local s={world=world,world_index=1,view="settlement",settlement_region=5}
local raw=string.rep(string.char(0,0,0,0),V.WIDTH*V.HEIGHT)
local n=0
local oldpaint=V.paint
V.paint=function(profile,checkpoint)
    assert(profile.key==p.key)
    n=n+1;checkpoint();checkpoint()
    return raw
end
local uploaded=0
local function upload(_,name,w,h,data,key)
    assert(name==V.NAME and w==V.WIDTH and h==V.HEIGHT and data==raw and key==p.key)
    uploaded=uploaded+1;return true
end
local t=0
local function now()t=t+.01;return t end
assert(not V.prepare(s,p,upload))
V.tick(s,now);assert(s.civic_valley_job and not s.civic_valley_cache)
-- Navigation cancels; no stale texture or completed stale render.
s.settlement_region=6;V.tick(s,now);assert(not s.civic_valley_job and not s.civic_valley_cache)
s.settlement_region=5;assert(not V.prepare(s,p,upload))
for i=1,4 do V.tick(s,now)end
assert(s.civic_valley_cache and s.civic_valley_cache.pixels==raw and n==2)
assert(s.scene_dirty and V.prepare(s,p,upload) and uploaded==1)
V.tick(s,now);assert(n==2)
local q=assert(V.profile(world,center,3.3,-1,.37))
assert(q.key~=p.key and not V.prepare(s,q,upload))
s.view="map";V.tick(s,now);assert(not s.civic_valley_target and not s.civic_valley_job)
assert(s.civic_valley_cache.key==p.key and #s.civic_valley_cache.pixels==786432)
V.paint=oldpaint
print("PASS: civic valley location, projection key, cancellation and one bounded cache")
