local E = require "scripts.eon"
local Timeline = require "tests.homeworld_timeline"
local function same(a,b)
    for k,v in pairs(a) do if type(v)=="table" then same(v,assert(b[k])) else assert(v==b[k]) end end
    for k in pairs(b) do assert(a[k]~=nil) end
end

local function verify(seed,kind,site,shelter)
    local before=E.WorldGen.generate(seed)
    local trial=Timeline.inspect(seed)
    local route=assert(trial[kind])
    assert(route.site==site and route.shelter==shelter)
    local a,b=route.witness.outbound,route.witness.inbound
    assert(a[1].node==site and a[1].t==0)
    assert(a[#a].node==shelter and a[#a].t<=3)
    assert(route.witness.shelter_until==6 and b[1].node==shelter and b[1].t==6)
    assert(b[#b].node==site and b[#b].t<=9)
    same(trial,Timeline.inspect(seed))
    same(before,E.WorldGen.generate(seed))
    print(("PASS %s seed %d: %d → %d, reach=%d return=%d"):format(kind,seed,site,shelter,a[#a].t,b[#b].t))
end
verify(1152019,"tidal",12,11)
verify(15050,"subglacial",2,3)

local neither=Timeline.inspect(3874973)
assert(not neither.tidal and not neither.subglacial)
local no_water=Timeline.inspect(15050,{water=.05,tide_strength=.12,surface_warmth=.25,
    deep_heat=.75,salts=.52,substrate=.72})
assert(not no_water.tidal and not no_water.subglacial)
print("PASS explicit no-witness controls")
