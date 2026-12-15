local E=require "scripts.eon"
local V=require "scripts.story_view"
local Art=require "scripts.story_steppe"
local Close=require "scripts.settlement_close_art"

local function find(seed,goal,id)
    local world=E.WorldGen.generate(seed)
    local s={world=world,rng=E.RNG.for_biosphere(world),season_duration=.65}
    V.connect(s,true)
    while world.meta.year<goal do
        if not V.advance(s) then V.action(s,"story_skip") end
    end
    for _,c in ipairs(world.chronicle.book.chapters) do if c.id==id then return c end end
end

local migr=assert(find(3874973,194,46))
local goods=assert(find(210086374,196,61))
assert(migr.region==93 and migr.moved==18 and migr.land.biome=="grassland")
assert(goods.region==25 and goods.delivered>0 and goods.land.biome=="grassland")
local a,b=migr.land,goods.land
local W,H=187,98
local function paint(r,seed) return Art.rasterize(r,seed,W,H,1.85) end
local exact=paint(a,3874973)
assert(#exact==W*H*4 and exact==paint(a,3874973))
assert(exact~=paint(b,210086374),"two snapshots should not use one painted backdrop")

local d={}
for k,v in pairs(a) do d[k]=v end
d.moisture,d.biomass,d.light=.77,0,13
for i=0,20 do
    local x=i/20
    local p1,p2,p3=Art.skyline(a,3874973,x)
    local q1,q2,q3=Art.skyline(d,3874973,x)
    assert(p1==q1 and p2==q2 and p3==q3,"changing light and soil cannot shift the hills")
    assert(p1<.79 and p2<.77 and p3<.73,"open country must not become a wall of mountains")
end
assert(exact~=paint(d,3874973))
local dry={}
for k,v in pairs(a) do dry[k]=v end
dry.biomass=0
assert(paint(dry,3874973)~=exact,"bare ground should have no plants")

local jumps=0
local worker=coroutine.create(function()
    return Art.rasterize(a,3874973,W,H,1.85,function()
        jumps=jumps+1
        coroutine.yield()
    end)
end)
local assembled
while coroutine.status(worker)~="dead" do
    local ok,pixels=coroutine.resume(worker)
    assert(ok,pixels)
    if pixels then assembled=pixels end
end
assert(jumps>H and assembled==exact,"sliced steppe must match uninterrupted art")

local lots=Close.story_sites(3874973,a,migr.era,migr.after.population)
local legacy=Close.rasterize(3874973,a,migr.era,6,a.light,true,migr.after.population)
local founded=Close.rasterize(3874973,a,migr.era,6,a.light,true,migr.after.population,false,false,true)
local native=Close.HERO_SIZE
local function alpha(px,py,raster)
    return raster:byte((math.floor(py*native/96)*native+math.floor(px*native/96))*4+4)
end
assert(alpha(48,20,legacy)>0 and alpha(48,20,founded)==0,"shared slab or drawn road survived")
for _,c in ipairs(lots) do
    assert(alpha(c.x,c.base+1,founded)>220,"anchoring lost the roof lot")
end
local other={id=goods.region,biome="temperate_forest"}
assert(Close.rasterize(8,other,0,6,9,true,60)==
    Close.rasterize(8,other,0,6,9,true,60,false,false,true),"steppe support leaked into other habitats")
print("Historical steppe: two real snapshots; stable hills, sparse flora, no shared slab; sliced output unchanged")
