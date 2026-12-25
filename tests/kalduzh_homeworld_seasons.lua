-- Test both-window access on fixtures and fixed seeded trial scenarios.
local E = require "scripts.eon"
local Season = require "tests.homeworld_season"
local function same(a,b)
    for k,v in pairs(a) do if type(v)=="table" then same(v,assert(b[k])) else assert(v==b[k]) end end
    for k in pairs(b) do assert(a[k]~=nil) end
end
local map={
    {id=1,elevation=.29,neighbors={2}},
    {id=2,elevation=.31,neighbors={3,1}},
    {id=3,elevation=.29,neighbors={2}},
}
local yes={state="pass",transit=true}
local only_transit={state="fail",transit=true}
local no={state="fail",transit=false}
local unknown={state="unknown",transit=false}
local first={yes,only_transit,yes}
local second={yes,only_transit,yes}
local paths=Season.find_pairs(map,first,second)
same(paths.linked,{{1,2,3}})
assert(paths.stable_count==2)
local cutoff=Season.find_pairs(map,first,second,{["2:3"]=true})
assert(cutoff.stable_count==2 and #cutoff.linked==0)
assert(#Season.find_pairs(map,first,{yes,no,yes}).linked==0)
assert(#Season.find_pairs(map,first,{yes,unknown,yes}).linked==0)
assert(#Season.find_pairs(map,{yes,only_transit,no},{no,only_transit,yes}).linked==0)
map[2].neighbors={1,3}
same(paths, Season.find_pairs(map,first,second))
map[3].neighbors={}
assert(#Season.find_pairs(map,first,second).linked==0)
print("PASS persistent endpoints, same corridor, cutoff and traversal order")

local shore={water=.49,tide_strength=.65,surface_warmth=.65,deep_heat=.22,salts=.54,substrate=.68}
local ice={water=.71,tide_strength=.12,surface_warmth=.25,deep_heat=.75,salts=.52,substrate=.72}
local seed=1152019
local w=E.WorldGen.generate(seed)
local a,b=Season.inspect(seed,shore),Season.inspect(15050)
assert(#a.tidal.linked>0 and #a.subglacial.linked==0)
assert(#b.subglacial.linked>0)
assert(#Season.inspect(seed,ice).subglacial.linked==0) -- previously passed the annual screen
same(a,Season.inspect(seed,shore)); same(b,Season.inspect(15050))
same(w,E.WorldGen.generate(seed))
print(("PASS seed %d: tidal %d stable / %d linked; under ice seed 15050: %d stable / %d linked"):format(
    seed,a.tidal.stable_count,#a.tidal.linked,b.subglacial.stable_count,#b.subglacial.linked))

local t,i,none=0,0,0
for s=1,64 do
    local r=Season.inspect(s*104729)
    local tidal,ice=#r.tidal.linked>0,#r.subglacial.linked>0
    if tidal then t=t+1 end
    if ice then i=i+1 end
    if not tidal and not ice then none=none+1 end
end
assert(t>0 and none>0)
print(("PASS experimental sample: tidal %d, under ice %d, neither %d"):format(t,i,none))
