-- Worker identity, starvation and cache rules without an engine or real clock.
local live=require "scripts.live_habitat"
local region={id=1,biome="boreal_forest"}
local function world() return {planet={map={regions={region}}}} end
local t=0
local function clock() return t end
local function setup()
    return {world=world(),world_index=1,view="map",selected_region=1,
        pixel_cache={put=function(self,key,raw,n)
            assert(n==#raw and raw==key)
            self[key]=raw
        end}}
end
local function request(s,key,node)
    live.request(s,region,key,key,function(checkpoint)
        s.paints=(s.paints or 0)+1
        for i=1,2 do t=t+.004;checkpoint() end
        return key,"rgba:"..key
    end,function(pixels)
        assert(pixels=="rgba:"..key)
        s.shown=node
    end)
end
local a=setup()
request(a,"winter","old")
assert(not a.paints)
live.tick(a,clock)
assert(a.paints==1 and not a.shown)
request(a,"winter","new")
live.tick(a,clock)
assert(not a.shown)
live.tick(a,clock)
assert(a.shown=="new" and a.paints==1 and a.pixel_cache.winter=="winter")

local b=setup()
request(b,"spring","unused")
live.tick(b,clock)
request(b,"summer","unused")
live.tick(b,clock)
request(b,"fall","latest")
live.tick(b,clock)
assert(not b.shown and b.pixel_cache.spring=="spring" and b.paints==1)
for _=1,3 do live.tick(b,clock) end
assert(b.shown=="latest" and b.paints==2 and b.pixel_cache.fall=="fall" and not b.pixel_cache.summer)
request(b,"summer","stale")
live.tick(b,clock)
live.cached(b,region,"fall")
for _=1,2 do live.tick(b,clock) end
assert(b.shown=="latest" and b.pixel_cache.summer=="summer" and not b.live_habitat_job and not b.live_habitat)

for _,change in ipairs({
    function(s) s.world=world() end,
    function(s) s.world_index=2 end,
    function(s) s.selected_region=2 end,
    function(s) s.world.planet.map.regions[1]={id=1,biome="temperate_forest"} end,
    function(s) s.paused=true end,
    function(s) s.view="region" end,
    function(s) s.live_habitat=nil end,
}) do
    local c=setup()
    request(c,"unused","unreachable")
    live.tick(c,clock)
    change(c)
    live.tick(c,clock)
    assert(not c.shown and not c.pixel_cache.unused and not c.live_habitat_job and not c.live_habitat)
end
print("live habitat: one raster, latest node, season cache, cancellation OK")
